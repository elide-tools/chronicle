//! Chronicle: Formal model annotation and extraction for Rust state machines.
//!
//! Annotate state machines, concurrent protocols, and invariants in your Rust
//! source code. Extract them into TLA+, JSON, or Graphviz DOT for formal
//! verification, LLM-powered analysis, or visualization.
//!
//! # Quick Start
//!
//! ```ignore
//! use chronicle::prelude::*;
//!
//! #[chronicle::machine(name = "my_fsm", doc = "Example state machine")]
//! enum MyState {
//!     #[chronicle::state(initial, to("Running"))]
//!     Idle,
//!     #[chronicle::state(to("Idle"), to("Done", when = "work_complete"))]
//!     Running,
//!     #[chronicle::state(terminal)]
//!     Done,
//! }
//! ```
//!
//! Then extract with: `cargo run -p chronicle-extract -- --json --tla --dot .`

pub mod ir;

/// Re-export all proc macros.
pub use chronicle_macros::*;

/// Convenient prelude for annotation consumers.
pub mod prelude {
  pub use chronicle_macros::{
    compose, invariant, machine, protocol, protocol_step, state, transition,
  };
}
