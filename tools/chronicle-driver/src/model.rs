#![allow(dead_code)]

use crate::analysis::atomic_ops::AtomicOp;
use crate::analysis::channels::ChannelModel;
use crate::analysis::concurrent_ops::{ActorModel, ProtocolStep};
use crate::analysis::shared_vars::SharedVariable;
use crate::analysis::state_machines::StateTransition;

/// Collected analysis results for a single crate.
#[derive(serde::Serialize, serde::Deserialize)]
pub struct ExtractedModel {
    pub crate_name: String,
    #[serde(default)]
    pub atomic_ops: Vec<AtomicOp>,
    #[serde(default)]
    pub state_transitions: Vec<StateTransition>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub concurrent_steps: Vec<ProtocolStep>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub shared_variables: Vec<SharedVariable>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub actor_models: Vec<ActorModel>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub channels: Vec<ChannelModel>,
}

impl ExtractedModel {
    pub fn new(crate_name: String) -> Self {
        Self {
            crate_name,
            atomic_ops: Vec::new(),
            state_transitions: Vec::new(),
            concurrent_steps: Vec::new(),
            shared_variables: Vec::new(),
            actor_models: Vec::new(),
            channels: Vec::new(),
        }
    }

    /// Emit results to stdout or a file (based on `CHRONICLE_OUTPUT` env var).
    /// If `CHRONICLE_JSON` is set, emit JSON instead of human-readable text.
    /// Skips emission for crates with no findings.
    pub fn emit(&self) {
        if self.atomic_ops.is_empty()
            && self.state_transitions.is_empty()
            && self.concurrent_steps.is_empty()
            && self.shared_variables.is_empty()
            && self.actor_models.is_empty()
            && self.channels.is_empty()
        {
            return;
        }
        let json_mode = std::env::var("CHRONICLE_JSON").is_ok();
        let output = if json_mode {
            serde_json::to_string_pretty(self).unwrap()
        } else {
            self.format()
        };

        if let Ok(path) = std::env::var("CHRONICLE_OUTPUT") {
            use std::io::Write;
            // Append mode so multiple crate analyses accumulate in one file.
            let file = std::fs::OpenOptions::new()
                .create(true)
                .append(true)
                .open(&path);
            match file {
                Ok(mut f) => {
                    let _ = f.write_all(output.as_bytes());
                    if json_mode {
                        let _ = f.write_all(b"\n");
                    }
                    eprintln!("chronicle-driver: appended results to {path}");
                }
                Err(e) => {
                    eprintln!("chronicle-driver: failed to write to {path}: {e}");
                }
            }
        } else {
            print!("{output}");
        }
    }

    fn format(&self) -> String {
        let mut out = String::new();
        out.push_str(&format!("=== Chronicle Model: {} ===\n\n", self.crate_name));

        if !self.atomic_ops.is_empty() {
            out.push_str(&format!(
                "--- Atomic Operations ({}) ---\n",
                self.atomic_ops.len()
            ));
            for op in &self.atomic_ops {
                out.push_str(&format!(
                    "  [{bb}] {ty}::{method}({val}{ordering}{ord2}) on `{place}` at {span}\n",
                    bb = op.bb,
                    ty = op.atomic_type,
                    method = op.method,
                    val = op
                        .value
                        .as_ref()
                        .map(|v| format!("{v}, "))
                        .unwrap_or_default(),
                    ordering = op.ordering,
                    ord2 = op
                        .ordering2
                        .as_ref()
                        .map(|o| format!(", {o}"))
                        .unwrap_or_default(),
                    place = op.place_description,
                    span = op.span,
                ));
            }
            out.push('\n');
        }

        if !self.state_transitions.is_empty() {
            out.push_str(&format!(
                "--- State Transitions ({}) ---\n",
                self.state_transitions.len()
            ));
            for tr in &self.state_transitions {
                let from = tr
                    .from_variant
                    .as_ref()
                    .map(|s| s.as_str())
                    .unwrap_or("?");
                out.push_str(&format!(
                    "  {machine}: {from} -> {to} in {func} at {span}\n",
                    machine = tr.machine_name,
                    to = tr.to_variant,
                    func = tr.function_name,
                    span = tr.span,
                ));
                if let Some(ref guard) = tr.guard_description {
                    out.push_str(&format!("    guard: {guard}\n"));
                }
            }
            out.push('\n');
        }

        if !self.concurrent_steps.is_empty() {
            out.push_str(&format!(
                "--- Concurrent Steps ({}) ---\n",
                self.concurrent_steps.len()
            ));
            for step in &self.concurrent_steps {
                out.push_str(&format!(
                    "  {}: {} actions (self_type: {})\n",
                    step.function_name,
                    step.actions.len(),
                    step.self_type.as_deref().unwrap_or("none"),
                ));
                for action in &step.actions {
                    format_step_action(&mut out, action, 4);
                }
            }
            out.push('\n');
        }

        if !self.shared_variables.is_empty() {
            out.push_str(&format!(
                "--- Shared Variables ({}) ---\n",
                self.shared_variables.len()
            ));
            for var in &self.shared_variables {
                out.push_str(&format!(
                    "  {} ({}): accessed by {}, methods: {}\n",
                    var.place,
                    var.atomic_type,
                    var.accessed_by.join(", "),
                    var.methods_used.join(", "),
                ));
            }
            out.push('\n');
        }

        if self.atomic_ops.is_empty()
            && self.state_transitions.is_empty()
            && self.concurrent_steps.is_empty()
            && self.shared_variables.is_empty()
            && self.actor_models.is_empty()
            && self.channels.is_empty()
        {
            out.push_str("(no findings)\n");
        }

        out
    }
}

fn format_step_action(out: &mut String, action: &crate::analysis::concurrent_ops::StepAction, indent: usize) {
    let pad: String = " ".repeat(indent);
    match action {
        crate::analysis::concurrent_ops::StepAction::AtomicOp {
            method,
            ordering,
            place,
            value,
            ..
        } => {
            let val_str = value
                .as_ref()
                .map(|v| format!("{v}, "))
                .unwrap_or_default();
            out.push_str(&format!("{pad}[atomic] {method}({val_str}{ordering}) on {place}\n"));
        }
        crate::analysis::concurrent_ops::StepAction::SideEffect {
            description, ..
        } => {
            out.push_str(&format!("{pad}[side_effect] {description}\n"));
        }
        crate::analysis::concurrent_ops::StepAction::Branch {
            condition,
            true_actions,
            false_actions,
            ..
        } => {
            out.push_str(&format!("{pad}[branch] {condition}\n"));
            for a in true_actions {
                format_step_action(out, a, indent + 2);
            }
            if !false_actions.is_empty() {
                out.push_str(&format!("{pad}  [else]\n"));
                for a in false_actions {
                    format_step_action(out, a, indent + 2);
                }
            }
        }
        crate::analysis::concurrent_ops::StepAction::InlinedCall {
            callee_name,
            callee_actions,
            ..
        } => {
            out.push_str(&format!("{pad}[inlined] {callee_name}\n"));
            for a in callee_actions {
                format_step_action(out, a, indent + 2);
            }
        }
    }
}
