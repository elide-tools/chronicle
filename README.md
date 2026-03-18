# Chronicle

Formal model extraction for Rust concurrent systems.

Chronicle extracts state machines, concurrent protocols, and invariants from
annotated Rust source code and emits [TLA+](https://lamport.azurewebsites.net/tla/tla.html)
specifications, JSON models, and Graphviz diagrams — then model-checks them with
[TLC](https://lamport.azurewebsites.net/tla/tools.html).

It has two extraction modes:

1. **Source-level** (`chronicle-extract`): parses `#[chronicle::*]` proc-macro
   annotations via `syn`. Fast, no compilation required.
2. **MIR-level** (`chronicle-driver`): a `rustc` driver that analyzes compiled
   MIR to extract atomic operations, state transitions, shared variables,
   channel usage, and concurrent protocol steps — including inlined calls and
   branch structure.

## What it found

Applied to [Elide](https://github.com/nickvdp/elide)'s HTTP server (~52K lines
of io_uring/epoll/kqueue/poll CQ code), TLC explored **3+ million distinct
states** and found **2 confirmed bugs**:

- **Dekker wakeup livelock** — the reactor's abort-block path doesn't drain the
  channel or clear the pending flag, causing permanent data loss and 100% CPU
  spin across all four I/O backends.
- **ResponseHandle double-response race** — check-then-act (load + store)
  instead of CAS lets both the handler and the timeout watchdog send responses
  to the same connection.

It also **verified** H2 flow control (RFC 9113, 2.9M states), channel drain
starvation avoidance (5 safety + 3 liveness properties), and that SeqCst
ordering on both sides of the Dekker protocol is necessary (weakening either
side breaks correctness).

See [`output/FINDINGS.md`](output/FINDINGS.md) for the full writeup with TLC
counterexamples and fix prescriptions.

## Annotation API

Annotations are zero-cost proc macros — they strip inner attributes and emit the
item unchanged. The extraction tools read them from source or MIR.

```rust
use chronicle::prelude::*;

#[chronicle::machine(
    name = "protocol_state",
    doc = "Per-connection protocol lifecycle",
    variable("send_window", "Int", init = "65535"),
)]
pub enum ProtocolState {
    #[chronicle::state(
        initial(when = "proxy_protocol_enabled"),
        to("PlainH1", when = "!tls_configured"),
        to("TlsHandshaking", when = "tls_configured"),
    )]
    ProxyProtocolAwait,

    #[chronicle::state(to("TlsH1"), to("TlsH2"))]
    TlsHandshaking,

    #[chronicle::state(terminal)]
    Closed,
}

#[chronicle::transition(
    machine = "protocol_state",
    from = "TlsHandshaking",
    to = "TlsH1",
    guard = "ALPN negotiated as HTTP/1.1",
    predicate = "alpn = \"h1\"",
)]
fn handle_tls_complete_h1(&mut self) { /* ... */ }

#[chronicle::invariant(
    machine = "protocol_state",
    doc = "H2 stream map only populated in H2 states",
    predicate = r#"state \notin {"TlsH2", "PlainH2"} => stream_count = 0"#,
)]
fn h2_streams_only_in_h2(&self) -> bool { /* ... */ }
```

Concurrent protocols model multi-actor coordination with memory ordering:

```rust
#[chronicle::protocol(
    name = "dekker_wakeup",
    doc = "Dekker-style mutual visibility for cross-thread reactor wakeup",
    actors("producer", "reactor"),
    variable("pending", "Bool", init = "FALSE"),
    variable("might_block", "Bool", init = "FALSE"),
    property("no_lost_wakeup", safety,
        "data pending implies reactor eventually drains it"),
)]
pub struct ChannelNotifier { /* ... */ }

#[chronicle::protocol_step(
    protocol = "dekker_wakeup",
    actor = "producer",
    ordering = "SeqCst",
    reads("might_block"),
    writes("pending"),
    effect = "pending' = TRUE",
)]
pub fn notify(&self) { /* ... */ }
```

Cross-machine compositions model coupling invariants:

```rust
#[chronicle::compose(
    name = "connection_lifecycle",
    members("protocol_state", "h2_stream_state"),
    invariant(r#"state \notin {"TlsH2", "PlainH2"} => h2_stream_state = "Closed""#),
)]
pub struct HttpConnectionHandler { /* ... */ }
```

## Usage

### Source-level extraction

```bash
cargo run -p chronicle-extract -- --all --out chronicle-out crates/
```

Emits TLA+ specs, JSON IR, and DOT diagrams for every annotated machine,
protocol, and composition.

### MIR-level extraction

The driver runs as a `RUSTC_WORKSPACE_WRAPPER`, hooking into `rustc`'s MIR
analysis pass:

```bash
cd tools/chronicle-driver
CHRONICLE_JSON=1 CHRONICLE_OUTPUT=out.json \
  cargo build -p your-crate -- \
  --config "build.rustc-workspace-wrapper='$(pwd)/target/debug/chronicle-driver'"
```

This extracts atomic operations with orderings, state transitions with source
locations, shared variable analysis, channel models, and concurrent protocol
steps with inlined call trees and branch structure.

### Model checking

Run TLC on generated specs:

```bash
java -jar tla2tools.jar -config output/tla/DekkerWakeup.cfg output/tla/DekkerWakeup.tla
```

## Repository layout

```
crates/
  chronicle/           Core library — IR types, prelude re-exports
  chronicle-macros/    Proc macros (#[machine], #[transition], #[invariant], ...)
  chronicle-extract/   Source-level extractor (syn-based, no compilation)
tools/
  chronicle-driver/    MIR-level rustc driver — atomic ops, state transitions,
                       concurrent protocol extraction, TLA+ emission
output/
  FINDINGS.md          Full writeup of bugs found and properties verified
  tla/                 Hand-written + generated TLA+ specs and TLC configs
  tla-*/               Concurrent/composed TLA+ specs
  chronicle-tla/       Auto-extracted per-enum TLA+ specs
  dot/                 Graphviz state machine diagrams (DOT + PNG)
  *.json               Extracted model data
  *.toml               Protocol configs for concurrent TLA+ generation
```

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT License](LICENSE-MIT), at your option.
