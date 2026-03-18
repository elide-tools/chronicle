//! Intermediate representation for extracted formal models.
//!
//! These types are shared between the `chronicle` library (for programmatic
//! access) and `chronicle-extract` (for source-level extraction + emission).

use serde::{Deserialize, Serialize};

/// Root container for all extracted models from a set of crates.
#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct ModelSet {
  /// All state machines.
  pub machines: Vec<Machine>,
  /// All concurrent protocols.
  pub protocols: Vec<Protocol>,
  /// All cross-machine compositions.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub compositions: Vec<Composition>,
}

// ---------------------------------------------------------------------------
// State machines
// ---------------------------------------------------------------------------

/// A state machine extracted from a `#[chronicle::machine]`-annotated enum.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Machine {
  /// Machine name (from `name = "..."`).
  pub name: String,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// Source file (relative to workspace root).
  pub file: String,
  /// Line number of the enum declaration.
  pub line: usize,
  /// All states (enum variants).
  pub states: Vec<State>,
  /// All transitions (from `#[state(to(...))]` on variants + `#[transition]` on functions).
  pub transitions: Vec<Transition>,
  /// All invariants (from `#[invariant]` on functions).
  pub invariants: Vec<Invariant>,
  /// Auxiliary variables beyond the state discriminant.
  ///
  /// These model queues, counters, windows, flags, etc. that the state machine
  /// operates on. Declared via `variable(...)` in the `#[machine]` attribute.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub variables: Vec<Variable>,
}

/// A state within a machine (an enum variant).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct State {
  /// Variant name.
  pub name: String,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// Whether this is an initial state.
  pub initial: bool,
  /// Condition under which this is an initial state (if conditional).
  #[serde(skip_serializing_if = "Option::is_none")]
  pub initial_when: Option<String>,
  /// Whether this is a terminal/absorbing state.
  pub terminal: bool,
  /// Named fields on this variant (for documentation).
  pub fields: Vec<String>,
}

/// A transition between states.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Transition {
  /// Source state name.
  pub from: String,
  /// Target state name.
  pub to: String,
  /// Guard condition (human-readable).
  #[serde(skip_serializing_if = "Option::is_none")]
  pub guard: Option<String>,
  /// TLA+ boolean expression for the guard. When present, emitted as a real
  /// predicate in the TLA+ spec rather than a comment.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub predicate: Option<String>,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// Function that implements this transition (if from `#[transition]`).
  #[serde(skip_serializing_if = "Option::is_none")]
  pub function: Option<String>,
  /// Source file of the implementing function.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub function_file: Option<String>,
  /// Line number of the implementing function.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub function_line: Option<usize>,
  /// Effects on auxiliary variables when this transition fires.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub effects: Vec<Effect>,
  /// Fairness constraint: "weak" (WF) or "strong" (SF).
  #[serde(skip_serializing_if = "Option::is_none")]
  pub fairness: Option<String>,
}

/// An effect on an auxiliary variable during a transition.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Effect {
  /// Variable name (must match a declared `Variable.name`).
  pub variable: String,
  /// TLA+ expression for the primed value (e.g., `send_window - frame_size`).
  pub expression: String,
}

/// An invariant predicate for a machine.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Invariant {
  /// Documentation string describing the invariant.
  pub doc: String,
  /// Function name that checks the invariant.
  pub function: String,
  /// Source file.
  pub file: String,
  /// Line number.
  pub line: usize,
  /// TLA+ boolean expression. When present, emitted as a real invariant
  /// predicate rather than `== TRUE`.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub predicate: Option<String>,
}

/// An auxiliary variable declared on a machine or protocol.
///
/// These model state beyond the enum discriminant — queues, counters, windows,
/// flags, buffers, etc.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Variable {
  /// Variable name (used in TLA+ expressions).
  pub name: String,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// TLA+ type expression: `"Bool"`, `"Nat"`, `"Int"`, `"0..N"`,
  /// `"{a, b, c}"`, `"Seq(Nat)"`, `"SUBSET Actors"`, etc.
  pub tla_type: String,
  /// TLA+ expression for the initial value.
  pub init: String,
}

// ---------------------------------------------------------------------------
// Concurrent protocols
// ---------------------------------------------------------------------------

/// A concurrent coordination protocol from `#[chronicle::protocol]`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Protocol {
  /// Protocol name.
  pub name: String,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// Source file.
  pub file: String,
  /// Line number.
  pub line: usize,
  /// Named actors/participants.
  pub actors: Vec<String>,
  /// Formal properties (safety, liveness).
  pub properties: Vec<ProtocolProperty>,
  /// Steps in the protocol.
  pub steps: Vec<ProtocolStep>,
  /// Shared variables manipulated by the protocol.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub variables: Vec<Variable>,
}

/// A formal property of a concurrent protocol.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProtocolProperty {
  /// Property name.
  pub name: String,
  /// Kind: "safety" or "liveness".
  pub kind: String,
  /// Human-readable description.
  pub doc: String,
  /// TLA+ temporal formula. When present, emitted as a real property
  /// (e.g., `[](pending => <>reactor_awake)`) rather than `== TRUE`.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub predicate: Option<String>,
}

/// A step within a concurrent protocol.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProtocolStep {
  /// Which actor performs this step.
  pub actor: String,
  /// Function name.
  pub function: String,
  /// Memory ordering used.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub ordering: Option<String>,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// Source file.
  pub file: String,
  /// Line number.
  pub line: usize,
  /// Variables read by this step.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub reads: Vec<String>,
  /// Variables written by this step.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub writes: Vec<String>,
  /// TLA+ precondition (enabling condition for this step).
  #[serde(skip_serializing_if = "Option::is_none")]
  pub precondition: Option<String>,
  /// TLA+ effect expression (next-state relation for written variables).
  #[serde(skip_serializing_if = "Option::is_none")]
  pub effect: Option<String>,
}

// ---------------------------------------------------------------------------
// Composition
// ---------------------------------------------------------------------------

/// A cross-machine composition from `#[chronicle::compose]`.
///
/// Models how multiple state machines interact — e.g., ProtocolState and
/// H2StreamState share the same connection, with coupling invariants.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Composition {
  /// Composition name.
  pub name: String,
  /// Documentation string.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub doc: Option<String>,
  /// Source file.
  pub file: String,
  /// Line number.
  pub line: usize,
  /// Names of composed machines/protocols.
  pub members: Vec<String>,
  /// TLA+ coupling invariants over the composed state space.
  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub invariants: Vec<String>,
}
