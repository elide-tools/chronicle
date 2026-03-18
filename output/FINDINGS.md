# Chronicle Formal Verification Findings

## Executive Summary

TLC model checking explored **3+ million distinct states** across 4 behavioral specs and found **2 confirmed bugs**:

- **BUG 1: Dekker abort-block livelock** — the reactor's abort-block path (all 4 CQ backends) doesn't drain the channel or clear pending, causing permanent data loss and 100% CPU. Fix: drain channels and clear pending in the abort path.
- **BUG 2: ResponseHandle double-response race** — the handler/watchdog timeout race uses check-then-act (load + store) instead of CAS, allowing both to send responses. Fix: replace with single `compare_exchange`.
- **VERIFIED: H2 flow control** — 8/8 safety invariants hold, 2 correctly violated per RFC 9113. Implementation correct.
- **VERIFIED: Channel drain** — 5 safety + 3 liveness properties hold. Self-re-notification necessary and sufficient.
- **VERIFIED: SeqCst ordering** — weakening either side of the Dekker protocol breaks correctness.

## System Overview

**14 state machines**, **1 concurrent protocol**, **105 transitions**, **6 invariants**, **4 protocol variables** annotated across `httpe`, `transport`, and `iocoreo` crates.

**4 hand-crafted behavioral TLA+ specifications** modeling actual concurrent dynamics:
- `DekkerWakeupBehavioral.tla` — producer/reactor notification protocol (12,394 states) **BUG FOUND**
- `H2FlowControl.tla` — RFC 9113 HTTP/2 flow control windows (2,906,270 states)
- `ChannelDrain.tla` — 5-channel priority drain with starvation avoidance (71,755 states)
- `ResponseHandleTimeout.tla` — handler/watchdog timeout race (26 states) **BUG FOUND**

---

## BUG FOUND: Dekker Wakeup Livelock

**Severity: High** | **File: `crates/transport/src/cq/queue_uring.rs:4612-4614`**

### Description

The reactor's abort-block path has a livelock. When the reactor sees `pending=true` and aborts its blocking wait, it clears `might_block` but does NOT drain the crossbeam channel or clear the `pending` flag.

### Reproduction (TLC counterexample from `DekkerWakeupBuggy.tla`)

1. **Producer 1** pushes data to channel, calls `notify()`:
   - `pending.swap(true, SeqCst)` — sets pending
   - `might_block.load(SeqCst)` — sees `false` (reactor is idle)
   - Skips eventfd write (reactor is awake)

2. **Reactor** enters blocking attempt:
   - `might_block.store(true, SeqCst)`
   - Checks `pending.load(SeqCst)` — sees `true`
   - Aborts block: `might_block.store(false, SeqCst)`
   - Falls through to CQ drain (NOT channel drain)
   - Returns — data still in channel, pending still true

3. **Producer 2** pushes data, calls `notify()`:
   - `pending.swap(true, SeqCst)` — `was_pending = true` (never cleared!)
   - `might_block.load(SeqCst)` — sees `false`
   - Skips eventfd write (was_pending=true, coalescing)

4. **Livelock**: Reactor keeps aborting block (pending=true), never drains channel, pending never cleared, eventfd never written.

### Current Code (Buggy)

```rust
// queue_uring.rs:4612-4614
if any_pending {
    self.might_block.store(false, Ordering::SeqCst);
    // Don't block — fall through to final drain.
    // BUG: "final drain" is a CQ drain, NOT a channel drain!
    // pending is never cleared, channel is never drained.
}
```

### Required Fix

In the abort-block path, the reactor must:
1. Call `handler.on_channel_ready(cq, channel_id)` for each pending channel
2. Call `notifier.clear_pending()` for each pending channel

### Affected Backends (ALL FOUR)

The same structural bug exists in all CQ backends:

| Backend | File | Line | Abort Behavior |
|---------|------|------|----------------|
| io_uring | `queue_uring.rs` | 4612 | Falls through to CQ drain (not channel drain) |
| poll | `queue_poll.rs` | 2448 | Sets timeout=0, returns immediately if n<=0 |
| epoll | `queue_epoll.rs` | 2860 | Sets timeout=0, same pattern |
| kqueue | `queue_kqueue.rs` | 1919 | Sets timeout=0, same pattern |

### Severity Analysis

**The livelock is structurally permanent.** Not high latency — **permanent data loss:**

1. **Subsequent producer sends don't help.** New `notify()` calls do `pending.swap(true)` which returns `was_pending=true` (never cleared), so they SKIP the eventfd write. Data accumulates in the channel indefinitely.

2. **Spin detection never triggers on io_uring.** Sweep timer CQEs (SWEEP_BACKEND_DRAIN at 100ms) periodically reset the spin counter (line 4663), so the 100-iteration threshold is never reached. **The reactor burns 100% CPU.**

3. **Single producer, single message is sufficient.** Producer sends once, sees `might_block=false`, skips eventfd. Reactor aborts, never drains. Data lost permanently.

4. **The cycle on each `poll_dispatch` call (io_uring):**
   - `io_uring_enter(min_complete=0)` — no channel CQEs (eventfd was never written)
   - First CQ drain — may find sweep timer CQEs (`drained_any=true`) but no channel CQEs
   - `might_block.store(true)` → check pending → `pending=true` → abort → `might_block.store(false)`
   - Final CQ drain — empty (no new `io_uring_enter` since first drain)
   - Return count (may be >0 from timer CQEs, resetting spin counter)
   - Loop forever

### Why It Hasn't Caused Visible Outages

Timer CQEs (`drained_any=true`) prevent the `!drained_any && count==0` guard (line 4598) from entering the blocking path on MOST iterations. The reactor only enters the might_block/pending check when no timer CQEs arrived in that iteration, which is a narrow window. This makes the triggering **probabilistic** — it requires precise interleaving timing.

Additionally, the legacy `on_wakeup()` path (triggered by general wakeup fd) drains all channels. If ANY of these fire (ConnectionGuard drops, explicit wakeup calls), the channel gets drained as a side effect.

### TLC Verification

- `DekkerWakeupBuggy.tla`: **7,246 distinct states**, TLC finds livelock violation of `NoLostWakeup`
- `DekkerWakeupBehavioral.tla` (fixed): **12,394 distinct states**, all properties pass

### Memory Ordering Experiments (`DekkerWakeupRelaxed.tla`)

| Experiment | Change | Result |
|------------|--------|--------|
| Baseline (SeqCst both sides) | None | **PASS** — no lost wakeups |
| Relaxed `is_pending()` | Reactor uses Relaxed instead of SeqCst | **FAIL** — reactor blocks with pending=TRUE (stale read) |
| Release `might_block.store()` | Reactor uses Release instead of SeqCst | **FAIL** — producer skips eventfd when reactor IS blocking (stale read) |
| Both relaxed | Both weakened | **FAIL** — both bugs compound |

**Conclusion**: SeqCst on BOTH sides of the Dekker protocol is necessary. Neither can be weakened independently. This validates the current ordering choices in `notify()` and `is_pending()`.

---

---

## BUG FOUND: ResponseHandle Double-Response Race

**Severity: High** | **File: `crates/httpe/src/cq/js_dispatch.rs:878-891`**

### Description

The JS response handler and the timeout watchdog can both send responses to the same connection due to a check-then-act race on the shared `timed_out: Arc<AtomicBool>`.

### Root Cause

The handler uses two separate atomic operations — `is_timed_out()` (Acquire load) then `cancel_watchdog()` (Release store) — while the watchdog uses a single CAS. The interleaving window between the load and store allows both threads to "win."

### Counterexample (TLC, `ResponseHandleTimeout.tla`)

1. Handler calls `is_timed_out()` → loads `false` (Acquire)
2. **Watchdog fires**: `compare_exchange(false, true)` succeeds → sends 504
3. Handler proceeds (cached `false`) → sends its response
4. Handler calls `cancel_watchdog()` → stores `true` (Release) — no-op, already true
5. **Two responses sent to the same connection.**

### The Drop Path Is Also Vulnerable

The Drop impl (line 1109-1143) calls `cancel_watchdog()` BEFORE sending the fallback 500, but this provides zero protection — the vulnerability is the gap between `is_timed_out()` and `cancel_watchdog()`, which are still two separate operations.

### Fix (TLC-verified in `ResponseHandleTimeout_Fixed.tla`)

Replace `is_timed_out()` + `cancel_watchdog()` with a single `compare_exchange`:

```rust
fn claim_response_slot(&self) -> bool {
    self.timed_out
        .compare_exchange(false, true, Ordering::AcqRel, Ordering::Acquire)
        .is_ok()
}
```

Each response method calls `claim_response_slot()` once and only proceeds if it wins. The watchdog already uses CAS. Since CAS is linearizable, exactly one side wins.

### TLC Verification

- `ResponseHandleTimeout.tla` (buggy, complete mode): **VIOLATION** — `NoDoubleResponse` violated at 26 distinct states
- `ResponseHandleTimeout.tla` (buggy, drop mode): **VIOLATION** — same race in Drop impl
- `ResponseHandleTimeout_Fixed.tla`: **PASS** — 16 distinct states, all properties hold

---

## VERIFIED: H2 Flow Control (RFC 9113)

**53,933,891 states generated, 2,906,270 distinct states** | `H2FlowControl.tla`

### Invariants That Hold

| Invariant | Description |
|-----------|-------------|
| TypeInvariant | All variables well-typed |
| ConnSendWindowNonNegative | Connection send window never goes negative |
| ConnRecvWindowNonNegative | Connection recv window never goes negative |
| NoWindowOverflow | No window exceeds MAX_WINDOW |
| MaxConcurrentStreamsRespected | Active streams <= limit |
| StreamRecvWindowNonNegative | Stream recv windows always >= 0 |
| ClosedStreamSendBlocked | Half-closed-local/closed streams cannot send |
| ClosedStreamRecvBlocked | Half-closed-remote/closed streams cannot recv |

### Intentionally Violated Invariants (confirms RFC semantics)

| Invariant | Why It's Violated | RFC Section |
|-----------|------------------|-------------|
| ConnectionWindowDominates | Stream windows are independent of connection window; sum(stream_windows) can exceed conn_window | 5.2 |
| StreamSendWindowsAlwaysNonNeg | SETTINGS_INITIAL_WINDOW_SIZE decrease can make stream send windows negative | 6.9.2 |

### Implementation Correctness

1. Uses `i64` for `send_window` to handle SETTINGS-induced negative values
2. `send_*_windowed` methods clamp via `.max(0)` before sending
3. WINDOW_UPDATE overflow checks correct (> 0x7FFF_FFFF)
4. SETTINGS delta applied only to non-Closed streams
5. Connection window not affected by SETTINGS (only WINDOW_UPDATE)

---

## VERIFIED: Channel Drain Starvation Avoidance

**313,844 states generated, 71,755 distinct states** | `ChannelDrain.tla`

### Properties Verified

| Property | Kind | Description | Result |
|----------|------|-------------|--------|
| TypeOK | Safety | All variables in expected domains | **PASS** |
| QueueNonNeg | Safety | Queue depths never go negative | **PASS** |
| NoStrandedItems | Safety | If queue>0 and reactor idle, notification is pending | **PASS** |
| Conservation | Safety | total_drained <= total_produced per channel | **PASS** |
| Accounting | Safety | queue + total_drained = total_produced (zero-loss) | **PASS** |
| EventuallyEmpty | Liveness | Every channel eventually drains to 0 | **PASS** |
| EventuallyAllDrained | Liveness | All produced items are eventually consumed | **PASS** |
| ProgressPerChannel | Liveness | Each channel makes progress under load | **PASS** |

### Stress Test (Asymmetric Drain Caps)

| Config | States | Result |
|--------|--------|--------|
| Uniform (DrainCap=2 all channels) | 71,755 distinct | **PASS** |
| Asymmetric (done=3, dns=2, outbound=2, ws=1, tunnel=1) | 62,841 distinct | **PASS** |

### Bug Detection Validation

A `ChannelDrain_Broken` variant was created with self-re-notification removed. TLC immediately found `NoStrandedItems` violated: after draining 2 of 3 DNS items (DrainCap=2), the remaining item sits with `notified[dns]=FALSE` and `reactor_state="idle"` — permanently stranded. This confirms the invariant is meaningful and would catch the real-world bug.

### Key Design Insights

1. **Self-re-notification is necessary and sufficient** for preventing item stranding
2. **Non-deterministic channel selection** (worst-case kernel scheduling) does not cause starvation
3. **Asymmetric drain caps** are safe — even tunnel at DrainCap=1 drains eventually
4. **Bounded drain latency** is structural: ceil(Q/D) cycles for Q queued items with cap D

### Drain Cap Configuration (Production)

| Channel | Cap | Priority |
|---------|-----|----------|
| DNS | 32 | 1 (highest) |
| Tunnel | 8 | 2 |
| Outbound | 16 | 3 |
| WebSocket | 16 | 4 |
| Done | 64 | 5 (lowest) |

---

## Auto-Generated Spec Results (15 state machines)

| Machine | States | Transitions | Distinct TLC States | Result |
|---------|--------|-------------|---------------------|--------|
| ProtocolState | 14 | 19 | 14 | PASS |
| OutboundState | 12 | 15 | 9 | PASS |
| H2StreamState | 4 | 6 | 4 | PASS |
| ResponseHandle | 3 | 3 | 3 | PASS |
| TurnState | 5 | 6 | 5 | PASS |
| WebrtcConnection | 6 | 8 | 6 | PASS |
| SocketState | 7 | 6 | 7 | PASS |
| CircuitState | 3 | 4 | 3 | PASS |
| ReadinessState | 4 | 3 | 4 | PASS |
| DownloadState | 6 | 8 | 6 | PASS |
| MigratedStreamState | 3 | 2 | 3 | PASS |
| UniStreamState | 2 | 1 | 2 | PASS |
| CqFutureState | 3 | 2 | 3 | PASS |
| SubmitResult | 4 | 0 | 0 | PASS (all terminal) |
| DekkerWakeup (extracted) | — | — | 1 | PASS |

---

## Annotation Coverage

| Category | Count | Notes |
|----------|-------|-------|
| State machines | 14 | Up from 8 (added CircuitState, ReadinessState, DownloadState, MigratedStreamState, UniStreamState, CqFutureState) |
| States | 74 | Across all machines |
| Transitions (variant-level) | 69 | `#[state(to(...))]` on enum variants |
| Transitions (function-level) | 36 | `#[chronicle::transition]` on functions |
| Invariants | 6 | All in `httpe/cq/invariants.rs` |
| Protocol variables | 4 | BOOLEANs on DekkerWakeup |
| Concurrent protocols | 1 | DekkerWakeup (2 actors, 3 steps) |

---

## What's NOT Yet Modeled

1. **ProtocolState transition functions** — the 16+ transition sites in handler.rs and outbound_handler.rs need `#[chronicle::transition]` annotations
2. **io_uring SQ backpressure** — what happens when the submission queue is full
3. **Connection pool lifecycle** — outbound connection reuse, keepalive, eviction
4. **TLS handshake interaction** — ProtocolState × TLS state machine
5. **Multi-reactor composition** — multiple CQ workers sharing fd space
6. **QUIC/H3 flow control** — separate from H2, uses noq-proto's window management
7. **Graceful shutdown** — ReadinessState × ProtocolState × drain ordering
