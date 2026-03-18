//! Procedural macros for the Chronicle formal model annotation system.
//!
//! All macros are **zero-cost passthrough** — they strip custom inner attributes
//! and emit the annotated item unchanged. The extraction tool (`chronicle-extract`)
//! reads these annotations directly from source via `syn`.

#![deny(unsafe_code)]

use proc_macro::TokenStream;
use quote::quote;
use syn::parse_macro_input;

// ---------------------------------------------------------------------------
// #[chronicle::machine(name = "...", doc = "...", variable(...), ...)]
// ---------------------------------------------------------------------------

/// Annotate an enum as a state machine.
///
/// Inner `#[state(...)]` attributes on variants declare initial/terminal
/// states and valid transitions. They are stripped from the output so rustc
/// does not see unknown attributes.
///
/// # Example
///
/// ```ignore
/// #[chronicle::machine(
///     name = "protocol_state",
///     doc = "Per-connection protocol lifecycle",
///     variable("send_window", "Int", init = "65535"),
/// )]
/// pub(crate) enum ProtocolState {
///     #[chronicle::state(
///         initial(when = "proxy_protocol_enabled"),
///         to("PlainH1", when = "!tls_configured"),
///         to("TlsHandshaking", when = "tls_configured"),
///     )]
///     ProxyProtocolAwait { buf: Vec<u8> },
///
///     #[chronicle::state(terminal)]
///     WsClosing,
/// }
/// ```
#[proc_macro_attribute]
pub fn machine(_attr: TokenStream, item: TokenStream) -> TokenStream {
  let mut input = parse_macro_input!(item as syn::ItemEnum);
  strip_state_attrs(&mut input);
  TokenStream::from(quote! { #input })
}

/// Strip `#[state(...)]` and `#[chronicle::state(...)]` attributes from enum variants.
fn strip_state_attrs(item: &mut syn::ItemEnum) {
  for variant in &mut item.variants {
    variant.attrs.retain(|attr| !is_state_attr(attr));
  }
}

/// Check if an attribute is `#[state(...)]` or `#[chronicle::state(...)]`.
fn is_state_attr(attr: &syn::Attribute) -> bool {
  let path = attr.path();
  if path.is_ident("state") {
    return true;
  }
  // Check for chronicle::state
  let segments: Vec<_> = path.segments.iter().collect();
  segments.len() == 2
    && segments[0].ident == "chronicle"
    && segments[1].ident == "state"
}

// ---------------------------------------------------------------------------
// #[chronicle::transition(machine = "...", from = "...", to = "...", ...)]
// ---------------------------------------------------------------------------

/// Annotate a function as a state transition implementation.
///
/// # Example
///
/// ```ignore
/// #[chronicle::transition(
///     machine = "protocol_state",
///     from = "TlsHandshaking",
///     to = "TlsH1",
///     guard = "ALPN negotiated as HTTP/1.1",
///     predicate = "alpn = \"h1\"",
///     effect = "tls_established' = TRUE",
///     fairness = "weak",
/// )]
/// fn handle_tls_complete_h1(&mut self, socket: i64) { ... }
/// ```
#[proc_macro_attribute]
pub fn transition(_attr: TokenStream, item: TokenStream) -> TokenStream {
  // Pure passthrough — the extractor reads the attr from source.
  item
}

// ---------------------------------------------------------------------------
// #[chronicle::invariant(machine = "...", doc = "...", predicate = "...")]
// ---------------------------------------------------------------------------

/// Annotate a function as an invariant predicate for a state machine.
///
/// # Example
///
/// ```ignore
/// #[chronicle::invariant(
///     machine = "protocol_state",
///     doc = "H2 stream map only populated in H2 states",
///     predicate = "state \\notin {\"TlsH2\", \"PlainH2\"} => stream_count = 0",
/// )]
/// fn h2_streams_only_in_h2(&self) -> bool { ... }
/// ```
#[proc_macro_attribute]
pub fn invariant(_attr: TokenStream, item: TokenStream) -> TokenStream {
  item
}

// ---------------------------------------------------------------------------
// #[chronicle::protocol(name = "...", actors(...), property(...), ...)]
// ---------------------------------------------------------------------------

/// Annotate a struct as a concurrent coordination protocol.
///
/// # Example
///
/// ```ignore
/// #[chronicle::protocol(
///     name = "dekker_wakeup",
///     doc = "Dekker-style mutual visibility for cross-thread reactor wakeup",
///     actors("producer", "reactor"),
///     variable("pending", "Bool", init = "FALSE"),
///     variable("might_block", "Bool", init = "FALSE"),
///     variable("data_in_channel", "Bool", init = "FALSE"),
///     property("no_lost_wakeup", safety,
///         "if producer.notify() and data is pending, reactor eventually drains it",
///         predicate = "[](data_in_channel /\\ pending => <>reactor_awake)"),
/// )]
/// pub struct ChannelNotifier { ... }
/// ```
#[proc_macro_attribute]
pub fn protocol(_attr: TokenStream, item: TokenStream) -> TokenStream {
  item
}

// ---------------------------------------------------------------------------
// #[chronicle::protocol_step(protocol = "...", actor = "...", ...)]
// ---------------------------------------------------------------------------

/// Annotate a function as a step in a concurrent protocol.
///
/// # Example
///
/// ```ignore
/// #[chronicle::protocol_step(
///     protocol = "dekker_wakeup",
///     actor = "producer",
///     ordering = "SeqCst",
///     doc = "Set pending, check might_block, conditionally write eventfd",
///     reads("might_block"),
///     writes("pending"),
///     precondition = "TRUE",
///     effect = "pending' = TRUE",
/// )]
/// pub fn notify(&self) { ... }
/// ```
#[proc_macro_attribute]
pub fn protocol_step(_attr: TokenStream, item: TokenStream) -> TokenStream {
  item
}

// ---------------------------------------------------------------------------
// #[chronicle::compose(name = "...", members(...), invariant("..."))]
// ---------------------------------------------------------------------------

/// Annotate a struct as a composition of multiple state machines/protocols.
///
/// Models cross-machine coupling invariants — e.g., when ProtocolState is in
/// "TlsH2", the H2StreamState machine must be active.
///
/// # Example
///
/// ```ignore
/// #[chronicle::compose(
///     name = "connection_lifecycle",
///     doc = "Inbound connection with multiplexed H2 streams",
///     members("protocol_state", "h2_stream_state"),
///     invariant("state \\notin {\"TlsH2\", \"PlainH2\"} => h2_stream_state = \"Closed\""),
/// )]
/// pub struct HttpConnectionHandler { ... }
/// ```
#[proc_macro_attribute]
pub fn compose(_attr: TokenStream, item: TokenStream) -> TokenStream {
  item
}

// ---------------------------------------------------------------------------
// #[chronicle::state(...)] — standalone, for use outside #[machine] enums
// ---------------------------------------------------------------------------

/// Standalone state annotation. Typically used inside `#[machine]`-annotated
/// enums (where it gets stripped automatically), but can also be used on
/// standalone structs/types that represent states.
#[proc_macro_attribute]
pub fn state(_attr: TokenStream, item: TokenStream) -> TokenStream {
  item
}
