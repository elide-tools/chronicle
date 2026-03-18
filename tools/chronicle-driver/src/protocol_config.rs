use std::collections::HashMap;

#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct ProtocolConfig {
    pub protocol: Vec<Protocol>,
}

#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct Protocol {
    pub name: String,
    #[serde(default)]
    pub actors: Vec<String>,
    #[serde(default)]
    pub actor: HashMap<String, ActorConfig>,
    #[serde(default)]
    pub shared: HashMap<String, SharedVarConfig>,
    #[serde(default)]
    pub side_effects: HashMap<String, SideEffectConfig>,
    #[serde(default)]
    pub properties: HashMap<String, String>,
    #[serde(default)]
    pub constants: HashMap<String, String>,
    #[serde(default)]
    pub composite_steps: Vec<CompositeStep>,
    #[serde(default)]
    pub reactor_model: Option<ReactorModel>,
    #[serde(default)]
    pub inlined_branches: HashMap<String, InlinedBranch>,
    /// Map from sanitized MIR local names to logical variable names.
    /// Used when Arc<AtomicBool> fields appear as different MIR locals
    /// (e.g. `_3`, `_4`, `_8`) in different functions but refer to the
    /// same shared variable.
    #[serde(default)]
    pub var_mapping: HashMap<String, String>,
}

/// Config-defined reactor (or any actor) state machine for parts that
/// MIR extraction can't derive (cross-crate callbacks, syscall blocking
/// semantics, iterator closure branching).
#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct ReactorModel {
    /// Which actor this model replaces extracted actions for.
    pub actor: String,
    /// The config-defined actions for this actor.
    pub actions: Vec<ReactorAction>,
}

/// A single reactor-side action defined in protocol config.
#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct ReactorAction {
    /// TLA+ action name (e.g. "dispatch_eventfd").
    pub name: String,
    /// PC value that guards this action.
    pub pc_guard: String,
    /// Optional guard condition (TLA+ expression, e.g. "woken = TRUE").
    #[serde(default)]
    pub condition: String,
    /// State updates as TLA+ primed expressions (e.g. "woken' = FALSE").
    #[serde(default)]
    pub effects: Vec<String>,
    /// PC value after this action.
    pub next_pc: String,
}

/// Config for synthesizing a Branch after an inlined call whose return value
/// gates subsequent actions. Used when the branch is in Iterator::any or
/// another cross-crate caller that MIR extraction can't see.
#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct InlinedBranch {
    /// The local variable name that captures the return value.
    pub var: String,
    /// Label for the branch point (used in PC labels).
    pub gates: String,
}

#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct CompositeStep {
    /// Which actor performs this composite step
    pub actor: String,
    /// Display name for this composite step
    pub name: String,
    /// Ordered list of actions. Each is either:
    /// - A side-effect key (e.g. "channel.send") that maps through side_effects config
    /// - A function name pattern that matches an extracted ProtocolStep
    pub sequence: Vec<String>,
}

#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct ActorConfig {
    /// Function name patterns to match (substring match on function_name)
    pub functions: Vec<String>,
    /// Number of instances: "1" or a constant name like "NUM_PRODUCERS"
    #[serde(default = "default_instances")]
    pub instances: String,
    /// Entry point function for call graph extraction. When set, the driver
    /// traverses the call graph from this function instead of matching
    /// individual functions by pattern.
    #[serde(default)]
    pub entry_fn: Option<String>,
    /// Whether this actor's entry function is a loop body.
    #[serde(default)]
    pub is_loop: bool,
}

fn default_instances() -> String {
    "1".to_string()
}

#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct SharedVarConfig {
    /// TLA+ type: "BOOLEAN", "Nat", "0..MAX_DATA", etc.
    #[serde(rename = "type")]
    pub tla_type: String,
    /// Initial value in TLA+
    pub init: String,
}

#[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
pub struct SideEffectConfig {
    /// TLA+ variable name this maps to
    pub var: String,
    /// Effect expression: "+1", "TRUE", "FALSE", "0", etc.
    pub effect: String,
}

pub fn load_protocol_config(path: &str) -> Result<ProtocolConfig, String> {
    let content =
        std::fs::read_to_string(path).map_err(|e| format!("failed to read {path}: {e}"))?;
    toml::from_str(&content).map_err(|e| format!("failed to parse {path}: {e}"))
}

impl Protocol {
    pub fn actor_for_function(&self, function_name: &str) -> Option<&str> {
        for (actor_name, config) in &self.actor {
            for pattern in &config.functions {
                if function_name.contains(pattern) {
                    return Some(actor_name);
                }
            }
        }
        None
    }
}
