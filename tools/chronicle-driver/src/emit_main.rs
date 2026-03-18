//! Post-processing tool for chronicle-driver JSON output.
//!
//! Reads one or more JSON model files and emits TLA+ specifications.
//!
//! Usage:
//!   chronicle-emit --tla --out <dir> <input.json> [input2.json ...]
//!   chronicle-emit --concurrent --protocol <path.toml> --out <dir> <input.json> [...]

// This binary does NOT use rustc_private — it's a pure Rust tool.
// But it shares model types with the driver.

mod analysis {
    pub mod atomic_ops {
        #[derive(serde::Serialize, serde::Deserialize)]
        pub struct AtomicOp {
            pub bb: String,
            pub atomic_type: String,
            pub method: String,
            pub ordering: String,
            pub ordering2: Option<String>,
            pub place_description: String,
            pub span: String,
        }
    }
    pub mod state_machines {
        #[derive(serde::Serialize, serde::Deserialize)]
        pub struct StateTransition {
            pub machine_name: String,
            pub machine_def_id: String,
            pub from_variant: Option<String>,
            pub to_variant: String,
            pub function_name: String,
            pub span: String,
            pub guard_description: Option<String>,
        }
    }
    pub mod concurrent_ops {
        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        pub struct ProtocolStep {
            pub function_name: String,
            pub function_def_id: String,
            pub actions: Vec<StepAction>,
            pub self_type: Option<String>,
            pub span: String,
        }

        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        #[serde(tag = "kind")]
        pub enum StepAction {
            AtomicOp {
                place: String,
                atomic_type: String,
                method: String,
                ordering: String,
                ordering2: Option<String>,
                #[serde(default)]
                value: Option<String>,
                has_return: bool,
                return_label: Option<String>,
                bb: u32,
                span: String,
            },
            SideEffect {
                description: String,
                callee: String,
                bb: u32,
                span: String,
            },
            Branch {
                condition: String,
                source_label: Option<String>,
                true_actions: Vec<StepAction>,
                false_actions: Vec<StepAction>,
                bb: u32,
            },
            InlinedCall {
                callee_name: String,
                callee_actions: Vec<StepAction>,
                bb: u32,
            },
        }

        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        pub struct ActorModel {
            pub name: String,
            pub entry_fn: String,
            pub is_loop: bool,
            pub loop_body: Vec<ActorAction>,
            pub reachable_fns: Vec<String>,
        }

        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        #[serde(tag = "kind")]
        pub enum ActorAction {
            AtomicStep {
                function_name: String,
                actions: Vec<StepAction>,
                span: String,
            },
            Dispatch {
                discriminant: String,
                arms: Vec<DispatchArm>,
                span: String,
            },
            Conditional {
                condition: String,
                then_actions: Vec<ActorAction>,
                else_actions: Vec<ActorAction>,
                span: String,
            },
            ChannelRecv {
                channel_type: String,
                blocking: bool,
                span: String,
            },
            ChannelSend {
                channel_type: String,
                span: String,
            },
            BlockingSyscall {
                syscall: String,
                span: String,
            },
            PlainCall {
                function_name: String,
                span: String,
            },
        }

        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        pub struct DispatchArm {
            pub label: String,
            pub actions: Vec<ActorAction>,
        }
    }
    pub mod shared_vars {
        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        pub struct SharedVariable {
            pub place: String,
            pub atomic_type: String,
            pub accessed_by: Vec<String>,
            pub methods_used: Vec<String>,
            pub orderings_used: Vec<String>,
        }
    }
    pub mod channels {
        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        pub struct ChannelModel {
            pub name: String,
            pub item_type: String,
            pub capacity: Option<u32>,
            pub senders: Vec<ChannelEndpoint>,
            pub receivers: Vec<ChannelEndpoint>,
        }

        #[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
        pub struct ChannelEndpoint {
            pub function_name: String,
            pub span: String,
        }
    }
}

mod model {
    #[derive(serde::Serialize, serde::Deserialize)]
    pub struct ExtractedModel {
        pub crate_name: String,
        pub atomic_ops: Vec<crate::analysis::atomic_ops::AtomicOp>,
        pub state_transitions: Vec<crate::analysis::state_machines::StateTransition>,
        #[serde(default)]
        pub concurrent_steps: Vec<crate::analysis::concurrent_ops::ProtocolStep>,
        #[serde(default)]
        pub shared_variables: Vec<crate::analysis::shared_vars::SharedVariable>,
        #[serde(default)]
        pub actor_models: Vec<crate::analysis::concurrent_ops::ActorModel>,
        #[serde(default)]
        pub channels: Vec<crate::analysis::channels::ChannelModel>,
    }
}

mod protocol_config {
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
        #[serde(default)]
        pub var_mapping: HashMap<String, String>,
    }

    #[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
    pub struct ReactorModel {
        pub actor: String,
        pub actions: Vec<ReactorAction>,
    }

    #[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
    pub struct ReactorAction {
        pub name: String,
        pub pc_guard: String,
        #[serde(default)]
        pub condition: String,
        #[serde(default)]
        pub effects: Vec<String>,
        pub next_pc: String,
    }

    #[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
    pub struct InlinedBranch {
        pub var: String,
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
        pub functions: Vec<String>,
        #[serde(default = "default_instances")]
        pub instances: String,
        #[serde(default)]
        pub entry_fn: Option<String>,
        #[serde(default)]
        pub is_loop: bool,
    }

    fn default_instances() -> String {
        "1".to_string()
    }

    #[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
    pub struct SharedVarConfig {
        #[serde(rename = "type")]
        pub tla_type: String,
        pub init: String,
    }

    #[derive(serde::Deserialize, serde::Serialize, Clone, Debug)]
    pub struct SideEffectConfig {
        pub var: String,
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
}

mod emit_tla;
mod emit_concurrent_tla;
mod emit_composed_tla;

fn main() {
    let args: Vec<String> = std::env::args().collect();

    let mut emit_tla = false;
    let mut emit_concurrent = false;
    let mut emit_composed = false;
    let mut out_dir = String::from(".");
    let mut protocol_path: Option<String> = None;
    let mut inputs = Vec::new();

    let mut i = 1;
    while i < args.len() {
        match args[i].as_str() {
            "--tla" => emit_tla = true,
            "--concurrent" => emit_concurrent = true,
            "--composed" => emit_composed = true,
            "--protocol" => {
                i += 1;
                if i < args.len() {
                    protocol_path = Some(args[i].clone());
                }
            }
            "--out" => {
                i += 1;
                if i < args.len() {
                    out_dir = args[i].clone();
                }
            }
            arg if !arg.starts_with('-') => inputs.push(arg.to_string()),
            other => {
                eprintln!("unknown flag: {other}");
                std::process::exit(1);
            }
        }
        i += 1;
    }

    if inputs.is_empty() {
        eprintln!("usage: chronicle-emit [--tla] [--concurrent --protocol <path>] [--composed --protocol <path>] --out <dir> <input.json> [...]");
        std::process::exit(1);
    }

    // Merge all input models.
    let mut merged = model::ExtractedModel {
        crate_name: String::new(),
        atomic_ops: Vec::new(),
        state_transitions: Vec::new(),
        concurrent_steps: Vec::new(),
        shared_variables: Vec::new(),
        actor_models: Vec::new(),
        channels: Vec::new(),
    };

    for path in &inputs {
        let content = std::fs::read_to_string(path).unwrap_or_else(|e| {
            eprintln!("failed to read {path}: {e}");
            std::process::exit(1);
        });
        // Handle concatenated JSON objects (one per line or multiple in one file).
        let models: Vec<model::ExtractedModel> = {
            // Try single JSON first.
            match serde_json::from_str::<model::ExtractedModel>(&content) {
                Ok(m) => vec![m],
                Err(_) => {
                    // Try as a stream of JSON objects.
                    let mut stream =
                        serde_json::Deserializer::from_str(&content).into_iter::<model::ExtractedModel>();
                    let mut ms = Vec::new();
                    while let Some(result) = stream.next() {
                        match result {
                            Ok(m) => ms.push(m),
                            Err(e) => {
                                eprintln!("failed to parse JSON object in {path}: {e}");
                                std::process::exit(1);
                            }
                        }
                    }
                    ms
                }
            }
        };
        for m in models {
            if merged.crate_name.is_empty() {
                merged.crate_name = m.crate_name;
            } else {
                merged.crate_name = format!("{} + {}", merged.crate_name, m.crate_name);
            }
            merged.atomic_ops.extend(m.atomic_ops);
            merged.state_transitions.extend(m.state_transitions);
            merged.concurrent_steps.extend(m.concurrent_steps);
            merged.shared_variables.extend(m.shared_variables);
            merged.actor_models.extend(m.actor_models);
            merged.channels.extend(m.channels);
        }
    }

    eprintln!(
        "loaded {} atomic ops, {} state transitions, {} concurrent steps, {} shared vars, {} actor models, {} channels from {} input(s)",
        merged.atomic_ops.len(),
        merged.state_transitions.len(),
        merged.concurrent_steps.len(),
        merged.shared_variables.len(),
        merged.actor_models.len(),
        merged.channels.len(),
        inputs.len()
    );

    if emit_tla {
        let specs = emit_tla::generate_tla_specs(&merged);
        std::fs::create_dir_all(&out_dir).unwrap();
        for (name, spec) in &specs {
            let path = format!("{out_dir}/{name}_Extracted.tla");
            std::fs::write(&path, spec).unwrap();
            eprintln!("wrote {path}");
        }
        eprintln!("generated {} TLA+ specs", specs.len());
    }

    if emit_concurrent {
        let config_path = protocol_path.as_deref().unwrap_or_else(|| {
            eprintln!("--concurrent requires --protocol <path>");
            std::process::exit(1);
        });
        let config = protocol_config::load_protocol_config(config_path).unwrap_or_else(|e| {
            eprintln!("{e}");
            std::process::exit(1);
        });
        std::fs::create_dir_all(&out_dir).unwrap();
        for protocol in &config.protocol {
            // Filter steps to functions mentioned in the protocol config.
            let relevant_steps: Vec<_> = merged
                .concurrent_steps
                .iter()
                .filter(|s| protocol.actor_for_function(&s.function_name).is_some())
                .cloned()
                .collect();
            let spec = emit_concurrent_tla::generate_concurrent_spec(
                &relevant_steps,
                &merged.shared_variables,
                protocol,
            );
            let path = format!("{out_dir}/{}_Concurrent.tla", protocol.name);
            std::fs::write(&path, &spec).unwrap();
            eprintln!("wrote {path}");
        }
    }

    if emit_composed {
        let config_path = protocol_path.as_deref().unwrap_or_else(|| {
            eprintln!("--composed requires --protocol <path>");
            std::process::exit(1);
        });
        let config = protocol_config::load_protocol_config(config_path).unwrap_or_else(|e| {
            eprintln!("{e}");
            std::process::exit(1);
        });

        if merged.actor_models.is_empty() {
            eprintln!("warning: --composed specified but no actor_models in input JSON; skipping");
        } else {
            std::fs::create_dir_all(&out_dir).unwrap();
            for protocol in &config.protocol {
                // Filter actor models to those named in the protocol config.
                let relevant_actors: Vec<_> = merged
                    .actor_models
                    .iter()
                    .filter(|am| protocol.actor.contains_key(&am.name))
                    .cloned()
                    .collect();

                let spec = emit_composed_tla::generate_composed_spec(
                    &relevant_actors,
                    &merged.channels,
                    &merged.shared_variables,
                    protocol,
                );
                let path = format!("{out_dir}/{}_Composed.tla", protocol.name);
                std::fs::write(&path, &spec).unwrap();
                eprintln!(
                    "wrote {path} ({} actors, {} channels)",
                    relevant_actors.len(),
                    merged.channels.len()
                );
            }
        }
    }
}
