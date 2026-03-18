//! Generate TLA+ specifications from extracted MIR models.
//!
//! Reads JSON from chronicle-driver and emits one TLA+ module per state machine.

use std::collections::{BTreeMap, BTreeSet, HashMap};

use crate::model::ExtractedModel;

/// A deduplicated state machine with unique transitions.
struct Machine {
    name: String,
    variants: BTreeSet<String>,
    /// (from, to) -> list of (function_name, span)
    transitions: BTreeMap<(String, String), Vec<(String, String)>>,
    /// Variants that appear as initial constructions (from = None)
    initial_variants: BTreeSet<String>,
}

impl Machine {
    fn new(name: String) -> Self {
        Self {
            name,
            variants: BTreeSet::new(),
            transitions: BTreeMap::new(),
            initial_variants: BTreeSet::new(),
        }
    }
}

/// Generate TLA+ specs for all state machines found in the model.
pub fn generate_tla_specs(model: &ExtractedModel) -> HashMap<String, String> {
    // Group transitions by machine name.
    let mut machines: HashMap<String, Machine> = HashMap::new();

    for tr in &model.state_transitions {
        let machine = machines
            .entry(tr.machine_name.clone())
            .or_insert_with(|| Machine::new(tr.machine_name.clone()));

        machine.variants.insert(tr.to_variant.clone());

        if let Some(ref from) = tr.from_variant {
            machine.variants.insert(from.clone());
            let key = (from.clone(), tr.to_variant.clone());
            machine
                .transitions
                .entry(key)
                .or_default()
                .push((tr.function_name.clone(), tr.span.clone()));
        } else {
            machine.initial_variants.insert(tr.to_variant.clone());
        }
    }

    let mut specs = HashMap::new();
    for (name, machine) in &machines {
        // Only generate TLA+ for machines with actual transitions (not just constructions).
        if !machine.transitions.is_empty() {
            specs.insert(name.clone(), emit_machine_spec(machine));
        }
    }
    specs
}

fn emit_machine_spec(machine: &Machine) -> String {
    let mut out = String::new();
    let mod_name = &machine.name;

    // Header
    out.push_str(&format!("---- MODULE {mod_name}_Extracted ----\n"));
    out.push_str("\\* Auto-generated from MIR extraction by chronicle-driver.\n");
    out.push_str("\\* DO NOT EDIT — regenerate from source.\n\n");
    out.push_str("EXTENDS Naturals, FiniteSets, Sequences\n\n");

    // State set
    out.push_str("\\* All observed states (enum variants)\n");
    out.push_str("States == {");
    let variants: Vec<&String> = machine.variants.iter().collect();
    for (i, v) in variants.iter().enumerate() {
        if i > 0 {
            out.push_str(", ");
        }
        out.push_str(&format!("\"{v}\""));
    }
    out.push_str("}\n\n");

    // Initial states
    out.push_str("\\* States that appear as initial constructions (no observed source state)\n");
    out.push_str("InitialStates == {");
    let initials: Vec<&String> = machine.initial_variants.iter().collect();
    for (i, v) in initials.iter().enumerate() {
        if i > 0 {
            out.push_str(", ");
        }
        out.push_str(&format!("\"{v}\""));
    }
    out.push_str("}\n\n");

    // Terminal states (appear as targets but never as sources of transitions)
    let source_states: BTreeSet<&String> = machine.transitions.keys().map(|(f, _)| f).collect();
    let terminal: Vec<&String> = machine
        .variants
        .iter()
        .filter(|v| !source_states.contains(v) && !machine.initial_variants.contains(*v))
        .collect();
    if !terminal.is_empty() {
        out.push_str("\\* Terminal states (appear as targets but never as transition sources)\n");
        out.push_str("TerminalStates == {");
        for (i, v) in terminal.iter().enumerate() {
            if i > 0 {
                out.push_str(", ");
            }
            out.push_str(&format!("\"{v}\""));
        }
        out.push_str("}\n\n");
    }

    // Variable
    out.push_str("VARIABLE state\n\n");

    // Type invariant
    out.push_str("TypeInvariant == state \\in States\n\n");

    // Allowed transitions set
    out.push_str("\\* Transition relation extracted from MIR.\n");
    out.push_str("\\* Each pair (from, to) was observed as an enum variant assignment\n");
    out.push_str("\\* dominated by a discriminant switch on the source variant.\n");
    out.push_str("AllowedTransitions == {\n");
    let transitions: Vec<(&(String, String), &Vec<(String, String)>)> =
        machine.transitions.iter().collect();
    for (i, ((from, to), locations)) in transitions.iter().enumerate() {
        let comma = if i + 1 < transitions.len() { "," } else { "" };
        out.push_str(&format!("  <<\"{from}\", \"{to}\">>{comma}"));
        // Add source locations as comments.
        if locations.len() == 1 {
            out.push_str(&format!("  \\* {}", locations[0].1));
        } else {
            out.push_str(&format!("  \\* {} locations", locations.len()));
        }
        out.push('\n');
    }
    out.push_str("}\n\n");

    // Init
    out.push_str("Init ==\n");
    out.push_str("  state \\in InitialStates\n\n");

    // Individual transition actions (one per unique from->to edge)
    for ((from, to), locations) in &machine.transitions {
        let action_name = format!("Transition_{from}_To_{to}");
        out.push_str(&format!("\\* Extracted from:\n"));
        for (func, span) in locations {
            out.push_str(&format!("\\*   {func} at {span}\n"));
        }
        out.push_str(&format!("{action_name} ==\n"));
        out.push_str(&format!("  /\\ state = \"{from}\"\n"));
        out.push_str(&format!("  /\\ state' = \"{to}\"\n\n"));
    }

    // Next
    out.push_str("Next ==\n");
    let mut first = true;
    for ((from, to), _) in &machine.transitions {
        let action_name = format!("Transition_{from}_To_{to}");
        if first {
            out.push_str(&format!("  \\/ {action_name}\n"));
            first = false;
        } else {
            out.push_str(&format!("  \\/ {action_name}\n"));
        }
    }
    out.push('\n');

    // Spec
    out.push_str("Spec == Init /\\ [][Next]_state /\\ WF_state(Next)\n\n");

    // Safety: only allowed transitions.
    // Expressed as an action formula: if state changes, the new value must be reachable.
    out.push_str("\\* Safety: every transition must be in the extracted transition set.\n");
    out.push_str("TransitionSafe ==\n");
    out.push_str("  \\E from \\in States, to \\in States :\n");
    out.push_str("    /\\ state = from\n");
    out.push_str("    /\\ state' = to\n");
    out.push_str("    /\\ <<from, to>> \\in AllowedTransitions\n\n");
    out.push_str("TransitionSafety == [][TransitionSafe \\/ UNCHANGED state]_state\n\n");

    // Reachability assertions (useful for TLC to check dead states)
    out.push_str("\\* Reachability: these properties should be VIOLATED by TLC,\n");
    out.push_str("\\* proving that the state is reachable. If TLC says \"satisfied\",\n");
    out.push_str("\\* the state is unreachable from the initial states.\n");
    for v in &machine.variants {
        out.push_str(&format!(
            "NeverReaches_{v} == state /= \"{v}\"\n"
        ));
    }
    out.push('\n');

    out.push_str("====\n");
    out
}
