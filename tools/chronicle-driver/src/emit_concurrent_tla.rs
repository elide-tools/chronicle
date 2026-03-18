//! Generate multi-actor interleaving TLA+ specifications from extracted protocol steps.
//!
//! Produces specs structurally similar to the hand-crafted `DekkerWakeupBehavioral.tla`:
//! - Per-actor PC variables with string labels
//! - Per-actor local variables for atomic return values
//! - One TLA+ action per atomic operation (PC-guarded, advances PC)
//! - Branch actions decomposed into true/false disjuncts
//! - Side-effect actions mapped through protocol config
//! - Fairness, Init, Next, Spec, and user-specified properties

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write;

use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
use crate::analysis::shared_vars::SharedVariable;
use crate::protocol_config::Protocol;

// ---------------------------------------------------------------------------
// Public entry point
// ---------------------------------------------------------------------------

/// Generate a complete TLA+ specification for a concurrent protocol.
///
/// `steps` are the extracted protocol steps (one per function with atomics).
/// `shared_vars` are the cross-function shared atomic variables.
/// `protocol` is the user-supplied protocol configuration (actors, types, properties).
pub fn generate_concurrent_spec(
    steps: &[ProtocolStep],
    shared_vars: &[SharedVariable],
    protocol: &Protocol,
) -> String {
    let mut ctx = EmitContext::new(protocol, steps, shared_vars);
    ctx.analyze();

    // Run validation if reactor_model is present.
    let warnings = ctx.validate_reactor_model();
    for w in &warnings {
        eprintln!("chronicle VALIDATION WARNING: {w}");
    }

    ctx.emit()
}

// ---------------------------------------------------------------------------
// Internal types
// ---------------------------------------------------------------------------

/// Flattened action from a protocol step, ready for TLA+ emission.
#[derive(Debug)]
struct FlatAction {
    /// TLA+ action name, e.g. "ProducerSwapPending"
    name: String,
    /// PC value that guards this action
    pc_guard: String,
    /// PC value after this action
    pc_next: String,
    /// Which actor this belongs to
    actor: String,
    /// The TLA+ body lines (state updates, excluding PC and UNCHANGED)
    updates: Vec<String>,
    /// Variables modified by this action (excluding PCs)
    modified_vars: BTreeSet<String>,
    /// Source comment (span or description)
    comment: String,
    /// If this is a branch-true or branch-false variant
    branch_guard: Option<String>,
}

/// Per-actor local variable inferred from atomic return values.
#[derive(Debug, Clone)]
struct LocalVar {
    /// TLA+ variable name, e.g. "was_pending"
    name: String,
    /// TLA+ type, e.g. "BOOLEAN"
    tla_type: String,
    /// TLA+ initial value, e.g. "FALSE"
    init: String,
    /// Which actor owns this
    actor: String,
}

/// Collected context for building the TLA+ spec.
struct EmitContext<'a> {
    protocol: &'a Protocol,
    steps: &'a [ProtocolStep],
    shared_vars: &'a [SharedVariable],

    // Derived during analyze():
    /// Map from normalized place (last segment) to TLA+ variable name
    shared_var_names: BTreeMap<String, String>,
    /// Shared variable TLA+ types (from protocol config)
    shared_var_types: BTreeMap<String, String>,
    /// Shared variable initial values (from protocol config)
    shared_var_inits: BTreeMap<String, String>,
    /// Side-effect variables (from protocol config)
    side_effect_vars: BTreeMap<String, String>,
    /// All per-actor local variables
    local_vars: Vec<LocalVar>,
    /// All flattened actions
    actions: Vec<FlatAction>,
    /// Per-actor PC state sets
    actor_pc_states: BTreeMap<String, BTreeSet<String>>,
    /// Multi-instance actors (instances != "1")
    multi_instance_actors: BTreeMap<String, String>,
    /// Map from atomic return_label to (local_var_name, tla_type) for branch guard generation.
    label_to_local: BTreeMap<String, (String, String)>,
    /// Tracks function patterns already matched for deduplication (Bug 6).
    seen_fn_patterns: BTreeSet<String>,
    /// Function names that were included after dedup (for header emission).
    included_functions: BTreeSet<String>,
}

impl<'a> EmitContext<'a> {
    fn new(
        protocol: &'a Protocol,
        steps: &'a [ProtocolStep],
        shared_vars: &'a [SharedVariable],
    ) -> Self {
        Self {
            protocol,
            steps,
            shared_vars,
            shared_var_names: BTreeMap::new(),
            shared_var_types: BTreeMap::new(),
            shared_var_inits: BTreeMap::new(),
            side_effect_vars: BTreeMap::new(),
            local_vars: Vec::new(),
            actions: Vec::new(),
            actor_pc_states: BTreeMap::new(),
            multi_instance_actors: BTreeMap::new(),
            label_to_local: BTreeMap::new(),
            seen_fn_patterns: BTreeSet::new(),
            included_functions: BTreeSet::new(),
        }
    }

    // -------------------------------------------------------------------
    // Analysis pass: flatten steps into actions, infer locals
    // -------------------------------------------------------------------

    fn analyze(&mut self) {
        // 0. Collect the set of function names that match any actor in the protocol.
        let relevant_functions: BTreeSet<String> = self
            .steps
            .iter()
            .filter(|s| self.protocol.actor_for_function(&s.function_name).is_some())
            .map(|s| s.function_name.clone())
            .collect();

        // Collect the set of shared var names listed in the protocol config's `shared` section.
        let config_shared_names: BTreeSet<String> =
            self.protocol.shared.keys().cloned().collect();

        // 1. Build shared variable name map, but ONLY for variables that are:
        //    (a) listed in protocol.shared config, OR
        //    (b) accessed by a function that matches the protocol's actor config.
        //    Apply var_mapping to collapse multiple MIR locals to one logical name.
        for sv in self.shared_vars {
            let raw_name = sanitize_tla_name(&sv.place);

            // Apply var_mapping: if this sanitized name has a mapping, use the
            // logical name instead. This collapses e.g. _3, _4, _8 → timed_out.
            let tla_name = self
                .protocol
                .var_mapping
                .get(&raw_name)
                .cloned()
                .unwrap_or_else(|| raw_name.clone());

            // Check relevance: is this var (by its mapped name) in the protocol
            // config's shared section, or accessed by a function matched to an actor?
            let in_config = config_shared_names.contains(&tla_name);
            let accessed_by_actor = sv
                .accessed_by
                .iter()
                .any(|f| relevant_functions.contains(f));

            if !in_config && !accessed_by_actor {
                continue; // Bug 2 fix: skip irrelevant shared vars.
            }

            // Map the original place to the (possibly mapped) TLA+ name.
            self.shared_var_names
                .insert(sv.place.clone(), tla_name.clone());
            // Only insert type/init if not already present (avoids overwriting
            // when multiple MIR locals collapse to the same logical name).
            if !self.shared_var_types.contains_key(&tla_name) {
                let default_type = atomic_type_to_tla(&sv.atomic_type);
                self.shared_var_types
                    .insert(tla_name.clone(), default_type.clone());
                self.shared_var_inits.insert(
                    tla_name.clone(),
                    default_init_for_type(&default_type),
                );
            }
        }

        // 2. Override types/inits from protocol config.
        for (config_name, config) in &self.protocol.shared {
            self.shared_var_types
                .insert(config_name.clone(), config.tla_type.clone());
            self.shared_var_inits
                .insert(config_name.clone(), config.init.clone());
        }

        // 3. Collect side-effect variable names from protocol config.
        //    Side-effect target variables that are NOT already in shared_var_types
        //    (i.e. not declared in protocol.shared or from atomic vars) must be
        //    inferred and added so they appear in VARIABLES, Init, TypeOK, and UNCHANGED.
        for (_, se_config) in &self.protocol.side_effects {
            let var = &se_config.var;
            self.side_effect_vars
                .insert(var.clone(), var.clone());

            // If this var is not already covered by shared_var_types (from atomics
            // or protocol.shared), add it with an inferred type.
            if !self.shared_var_types.contains_key(var)
                && !self.protocol.shared.contains_key(var)
            {
                let (tla_type, init) = infer_side_effect_type(&se_config.effect);
                self.shared_var_types.insert(var.clone(), tla_type);
                self.shared_var_inits.insert(var.clone(), init);
            }
        }

        // 4. Identify multi-instance actors.
        for (actor_name, actor_config) in &self.protocol.actor {
            if actor_config.instances != "1" {
                self.multi_instance_actors
                    .insert(actor_name.clone(), actor_config.instances.clone());
            }
        }

        // 5. Flatten each step's actions into FlatActions, grouping by actor.
        //    Bug 6 fix: deduplicate steps that match the same function pattern.
        //    If two steps match the same pattern (e.g. both epoll and uring
        //    `poll_dispatch` match the "poll_dispatch" pattern), keep only the first.
        //
        //    Also suppress standalone functions that are already inlined into
        //    another function in the same actor (e.g. is_timed_out inlined
        //    into complete_raw via InlinedCall).
        let inlined_callees: BTreeSet<String> = self
            .steps
            .iter()
            .filter(|s| self.protocol.actor_for_function(&s.function_name).is_some())
            .flat_map(|s| collect_inlined_callees(&s.actions))
            .collect();

        for step in self.steps {
            let Some(actor_name) = self.protocol.actor_for_function(&step.function_name) else {
                continue;
            };

            // Skip functions that are already inlined into another function
            // in the same actor (avoids duplicate idle→idle standalone actions).
            if inlined_callees.iter().any(|c| step.function_name.contains(c.as_str())) {
                // Check that a non-standalone step for the same actor also exists.
                let has_caller = self.steps.iter().any(|other| {
                    other.function_name != step.function_name
                        && self.protocol.actor_for_function(&other.function_name)
                            == Some(actor_name)
                        && collect_inlined_callees(&other.actions)
                            .iter()
                            .any(|c| step.function_name.contains(c.as_str()))
                });
                if has_caller {
                    continue;
                }
            }

            // Find which pattern matched.
            let matched_pattern = self.protocol.actor[actor_name]
                .functions
                .iter()
                .find(|pat| step.function_name.contains(pat.as_str()))
                .cloned();
            if let Some(ref pat) = matched_pattern {
                let dedup_key = format!("{actor_name}::{pat}");
                if !self.seen_fn_patterns.insert(dedup_key) {
                    // Already processed a step matching this pattern for this actor.
                    continue;
                }
            }

            self.included_functions.insert(step.function_name.clone());

            let actor = actor_name.to_string();
            let fn_short = short_function_name(&step.function_name);

            // Initialize PC state set for this actor.
            let pc_states = self
                .actor_pc_states
                .entry(actor.clone())
                .or_insert_with(BTreeSet::new);
            pc_states.insert("idle".to_string());

            let mut step_idx = 0usize;
            self.flatten_actions(
                &step.actions,
                &actor,
                &fn_short,
                &step.span,
                &mut step_idx,
                "idle",
                "idle",
            );

            // The last action should transition back to "idle" (or the caller does).
            // We already handle this in flatten_actions by setting pc_next on the
            // final action to "idle" when it's a terminal step.
        }

        // 6. Process composite steps.
        //    A composite step prepends side-effect actions before a function's extracted
        //    actions so that the TLA+ model captures the full caller sequence.
        //    For example, NotifyingSender::send() calls channel.send() then notify(),
        //    but notify() alone doesn't contain channel.send().
        self.apply_composite_steps();

        // 7. Apply reactor_model: replace extracted actions for the specified actor
        //    with config-defined actions. This handles cross-crate callbacks, blocking
        //    syscalls, and iterator closure branching that MIR extraction can't derive.
        self.apply_reactor_model();

        // 8. Apply inlined_branches: synthesize Branch actions after inlined calls
        //    whose return value gates subsequent actions.
        self.apply_inlined_branches();

        // 9. Prune dead variables: remove shared/local variables that no action
        //    reads or writes. This happens when reactor_model replaces extracted
        //    actions that referenced certain atomics (e.g. wakeup_flag in Dekker).
        self.prune_dead_variables();
    }

    /// Apply composite steps: for each composite step in the protocol config,
    /// prepend side-effect actions before the matched function's extracted actions.
    ///
    /// This handles the case where the caller (e.g. `NotifyingSender::send()`) performs
    /// a side-effect (e.g. `channel.send()`) before calling the function we extracted
    /// (e.g. `ChannelNotifier::notify()`). The composite step stitches them together
    /// so the TLA+ model sees: idle → push_data → notify_step_1 → ... → idle.
    fn apply_composite_steps(&mut self) {
        for composite in &self.protocol.composite_steps.clone() {
            let actor = &composite.actor;

            // Find the function pattern entry in the sequence (the one that matches
            // an extracted ProtocolStep, not a side-effect key).
            let fn_pattern = composite.sequence.iter().find(|entry| {
                !self.protocol.side_effects.contains_key(entry.as_str())
            });
            let Some(fn_pattern) = fn_pattern else {
                continue;
            };

            // Find the first action from this actor whose pc_guard is "idle".
            // This is the entry point of the extracted function for this actor.
            // We also need it to match the function pattern.
            let _fn_short = fn_pattern.rsplit("::").next().unwrap_or(fn_pattern);

            // Find the index of the first action for this actor that starts from "idle"
            // and whose name contains the function's CamelCase prefix.
            let first_fn_action_idx = self.actions.iter().position(|a| {
                a.actor == *actor && a.pc_guard == "idle"
            });

            let Some(first_idx) = first_fn_action_idx else {
                continue;
            };

            // Collect the side-effect entries that come BEFORE the function in the sequence.
            let mut prepend_effects: Vec<&str> = Vec::new();
            for entry in &composite.sequence {
                if self.protocol.side_effects.contains_key(entry.as_str()) {
                    prepend_effects.push(entry);
                } else {
                    // Reached the function entry; stop collecting side effects.
                    break;
                }
            }

            if prepend_effects.is_empty() {
                continue;
            }

            // Build new FlatActions for each side-effect to prepend.
            // The chain: idle → composite_step_1 → composite_step_2 → ... → (function's old first PC)
            // We need to retarget the function's first action from pc_guard="idle" to a new PC.
            let mut new_actions: Vec<FlatAction> = Vec::new();
            let mut current_pc = "idle".to_string();

            for (i, se_key) in prepend_effects.iter().enumerate() {
                let se_config = &self.protocol.side_effects[*se_key];
                let _step_name = format!("{}_{}", composite.name, i);

                let next_pc = if i + 1 < prepend_effects.len() {
                    // Chain to next prepended side-effect.
                    format!("{}_{}", composite.name, i + 1)
                } else {
                    // Chain to the function's first step. We'll create a new PC
                    // for the function's former "idle" entry.
                    format!("{}_fn", composite.name)
                };

                // Register the new PC states.
                self.actor_pc_states
                    .entry(actor.clone())
                    .or_default()
                    .insert(next_pc.clone());

                let var = &se_config.var;
                let effect = &se_config.effect;
                let mut updates = Vec::new();
                let mut modified = BTreeSet::new();

                if effect.starts_with('+') {
                    let delta = effect.trim_start_matches('+');
                    updates.push(format!("{var}' = {var} + {delta}"));
                } else if effect.starts_with('-') {
                    let delta = effect.trim_start_matches('-');
                    updates.push(format!("{var}' = {var} - {delta}"));
                } else {
                    updates.push(format!("{var}' = {effect}"));
                }
                modified.insert(var.clone());

                // For counter side-effects with a bounded type (e.g. "0..MAX_DATA"),
                // add a guard to prevent overflow.
                let guard = if effect.starts_with('+') {
                    // Look up the type of this variable.
                    if let Some(tla_type) = self.shared_var_types.get(var) {
                        if let Some((_, upper)) = tla_type.split_once("..") {
                            Some(format!("{var} < {upper}"))
                        } else {
                            None
                        }
                    } else {
                        None
                    }
                } else {
                    None
                };

                let action_name = format!(
                    "{}{}",
                    capitalize(actor),
                    capitalize_snake(&format!("{}_{}", composite.name, se_key))
                );

                new_actions.push(FlatAction {
                    name: action_name,
                    pc_guard: current_pc.clone(),
                    pc_next: next_pc.clone(),
                    actor: actor.clone(),
                    updates,
                    modified_vars: modified,
                    comment: format!("composite step '{}': {}", composite.name, se_key),
                    branch_guard: guard,
                });

                current_pc = next_pc;
            }

            // Retarget the function's first action: change its pc_guard from "idle"
            // to the last composite step's pc_next (which is "{composite.name}_fn").
            let fn_new_entry_pc = format!("{}_fn", composite.name);
            self.actions[first_idx].pc_guard = fn_new_entry_pc;

            // Insert the new composite actions before the function's actions.
            // We insert them at the position of the first function action.
            for (i, action) in new_actions.into_iter().enumerate() {
                self.actions.insert(first_idx + i, action);
            }
        }
    }

    /// Replace extracted actions for the reactor_model's actor with config-defined
    /// actions. The config provides the control flow skeleton (PC states, guards,
    /// effects) for parts that MIR extraction can't derive.
    fn apply_reactor_model(&mut self) {
        let Some(ref reactor_model) = self.protocol.reactor_model else {
            return;
        };
        let actor = &reactor_model.actor;

        // Remove all extracted actions for this actor.
        self.actions.retain(|a| a.actor != *actor);

        // Clear and rebuild PC states for this actor.
        let pc_states = self.actor_pc_states.entry(actor.clone()).or_default();
        pc_states.clear();

        // Generate FlatActions from config-defined reactor actions.
        for ra in &reactor_model.actions {
            pc_states.insert(ra.pc_guard.clone());
            pc_states.insert(ra.next_pc.clone());

            let action_name = format!(
                "{}{}",
                capitalize(actor),
                capitalize_snake(&ra.name),
            );

            let mut updates = Vec::new();
            let mut modified = BTreeSet::new();

            for effect in &ra.effects {
                updates.push(effect.clone());
                // Extract variable name from "var' = ..." pattern.
                if let Some(var_name) = effect.split("'").next() {
                    let var_name = var_name.trim().to_string();
                    modified.insert(var_name.clone());
                    // Ensure the variable exists in shared_var_types if not already.
                    if !self.shared_var_types.contains_key(&var_name) {
                        // Try to infer from the effect value.
                        let rhs = effect.split('=').nth(1).map(|s| s.trim()).unwrap_or("FALSE");
                        let tla_type = if rhs == "TRUE" || rhs == "FALSE" {
                            "BOOLEAN"
                        } else {
                            "Nat"
                        };
                        self.shared_var_types.insert(var_name.clone(), tla_type.to_string());
                        self.shared_var_inits.insert(
                            var_name,
                            default_init_for_type(tla_type),
                        );
                    }
                }
            }

            let branch_guard = if ra.condition.is_empty() {
                None
            } else {
                Some(ra.condition.clone())
            };

            self.actions.push(FlatAction {
                name: action_name,
                pc_guard: ra.pc_guard.clone(),
                pc_next: ra.next_pc.clone(),
                actor: actor.clone(),
                updates,
                modified_vars: modified,
                comment: format!("reactor model: {}", ra.name),
                branch_guard,
            });
        }
    }

    /// Synthesize Branch actions after inlined calls whose return value gates
    /// subsequent actions. Operates on the already-flattened FlatActions by
    /// finding load actions that set the branch variable, then inserting
    /// branch-true (early return) and branch-false (continue) actions.
    fn apply_inlined_branches(&mut self) {
        if self.protocol.inlined_branches.is_empty() {
            return;
        }

        for (callee, branch_config) in &self.protocol.inlined_branches.clone() {
            eprintln!(
                "chronicle: inlined_branch config: callee={callee} var={} gates={}",
                branch_config.var, branch_config.gates
            );

            // For each actor, find the longest PC chain starting at "idle"
            // and look for a load that sets the branch variable.
            let actors: Vec<String> = self.actor_pc_states.keys().cloned().collect();
            for actor in &actors {
                // Build a PC chain: find actions that link idle → ... → idle.
                let chain = self.find_actor_pc_chain(actor);
                if chain.is_empty() {
                    continue;
                }

                // Find the load action in the chain that sets branch_config.var.
                let load_idx = chain.iter().position(|idx| {
                    let action = &self.actions[*idx];
                    // Check if this action sets the branch var via an update like
                    // "saw_flag' = ..." (the load captures the return value).
                    action.modified_vars.contains(&branch_config.var)
                        && action.updates.iter().any(|u| {
                            u.starts_with(&format!("{}' = ", branch_config.var))
                        })
                });

                let Some(load_pos) = load_idx else {
                    continue;
                };

                eprintln!(
                    "chronicle: inlined_branch: found load of '{}' at chain position {} for actor '{}'",
                    branch_config.var, load_pos, actor
                );

                // The load action transitions to some next_pc. We insert a branch
                // between the load and whatever follows it.
                let load_action_idx = chain[load_pos];
                let load_next_pc = self.actions[load_action_idx].pc_next.clone();

                // New branch PC: the load now goes to a branch decision point.
                let branch_pc = format!("{}_branch", branch_config.gates);
                self.actions[load_action_idx].pc_next = branch_pc.clone();
                self.actor_pc_states
                    .entry(actor.clone())
                    .or_default()
                    .insert(branch_pc.clone());

                // TRUE branch: early return to "idle" (e.g., timed out → skip send).
                let true_name = format!(
                    "{}BranchTrue_{}",
                    capitalize(actor),
                    branch_config.gates
                );
                self.actions.push(FlatAction {
                    name: true_name,
                    pc_guard: branch_pc.clone(),
                    pc_next: "idle".to_string(),
                    actor: actor.clone(),
                    updates: Vec::new(),
                    modified_vars: BTreeSet::new(),
                    comment: format!(
                        "branch: {} = TRUE (early-return)",
                        branch_config.var
                    ),
                    branch_guard: Some(format!(
                        "{} = TRUE",
                        branch_config.var
                    )),
                });

                // FALSE branch: continue to whatever the load was going to do.
                let false_name = format!(
                    "{}BranchFalse_{}",
                    capitalize(actor),
                    branch_config.gates
                );
                // The false path goes to whatever the load's original next_pc was
                // (which links to the remaining chain — e.g., the store action).
                let false_next = if load_next_pc == "idle" {
                    // If load was the last action, create a new PC for the false path.
                    let pc = format!("{}_false", branch_config.gates);
                    self.actor_pc_states
                        .entry(actor.clone())
                        .or_default()
                        .insert(pc.clone());
                    pc
                } else {
                    load_next_pc.clone()
                };
                self.actions.push(FlatAction {
                    name: false_name,
                    pc_guard: branch_pc.clone(),
                    pc_next: false_next,
                    actor: actor.clone(),
                    updates: Vec::new(),
                    modified_vars: BTreeSet::new(),
                    comment: format!(
                        "branch: {} = FALSE (continue)",
                        branch_config.var
                    ),
                    branch_guard: Some(format!(
                        "{} = FALSE",
                        branch_config.var
                    )),
                });

                let remaining_count = chain.len() - load_pos - 1;
                eprintln!(
                    "chronicle: inlined_branch: inserted branch on '{}', {} continue actions",
                    branch_config.var, remaining_count
                );
            }
        }
    }

    /// Find the longest PC chain for an actor starting and ending at "idle".
    /// Returns indices into self.actions.
    fn find_actor_pc_chain(&self, actor: &str) -> Vec<usize> {
        // Find all actions for this actor that start at "idle".
        let idle_starts: Vec<usize> = self
            .actions
            .iter()
            .enumerate()
            .filter(|(_, a)| a.actor == actor && a.pc_guard == "idle")
            .map(|(i, _)| i)
            .collect();

        let mut best_chain: Vec<usize> = Vec::new();

        for &start_idx in &idle_starts {
            let mut chain = vec![start_idx];
            let mut current_pc = self.actions[start_idx].pc_next.clone();

            while current_pc != "idle" {
                // Find the action guarded by current_pc.
                let next = self
                    .actions
                    .iter()
                    .enumerate()
                    .find(|(_, a)| a.actor == actor && a.pc_guard == current_pc);
                match next {
                    Some((idx, action)) => {
                        chain.push(idx);
                        current_pc = action.pc_next.clone();
                    }
                    None => break,
                }
            }

            if chain.len() > best_chain.len() {
                best_chain = chain;
            }
        }

        best_chain
    }

    /// Remove shared variables and local variables that no action reads or writes.
    /// This happens when reactor_model replaces extracted actions that referenced
    /// certain atomics (e.g. wakeup_flag extracted from poll_dispatch but unused
    /// by the config-defined reactor model).
    fn prune_dead_variables(&mut self) {
        // Collect all variable names that appear in any action's modified_vars
        // or updates (which capture both reads and writes as TLA+ expressions).
        let mut alive: BTreeSet<String> = BTreeSet::new();
        for action in &self.actions {
            for var in &action.modified_vars {
                alive.insert(var.clone());
            }
            for update in &action.updates {
                // Scan update text for variable name references.
                for name in self.shared_var_types.keys() {
                    if update.contains(name.as_str()) {
                        alive.insert(name.clone());
                    }
                }
                for lv in &self.local_vars {
                    if update.contains(lv.name.as_str()) {
                        alive.insert(lv.name.clone());
                    }
                }
            }
            if let Some(ref guard) = action.branch_guard {
                for name in self.shared_var_types.keys() {
                    if guard.contains(name.as_str()) {
                        alive.insert(name.clone());
                    }
                }
                for lv in &self.local_vars {
                    if guard.contains(lv.name.as_str()) {
                        alive.insert(lv.name.clone());
                    }
                }
            }
        }

        // Also check properties — a variable referenced in a property must stay.
        for prop_expr in self.protocol.properties.values() {
            for name in self.shared_var_types.keys() {
                if prop_expr.contains(name.as_str()) {
                    alive.insert(name.clone());
                }
            }
            for lv in &self.local_vars {
                if prop_expr.contains(lv.name.as_str()) {
                    alive.insert(lv.name.clone());
                }
            }
        }

        // Prune shared vars.
        let dead_shared: Vec<String> = self
            .shared_var_types
            .keys()
            .filter(|name| !alive.contains(name.as_str()))
            .cloned()
            .collect();
        for name in &dead_shared {
            eprintln!("chronicle: pruned dead shared variable '{name}'");
            self.shared_var_types.remove(name);
            self.shared_var_inits.remove(name);
            // Also remove from shared_var_names map (reverse lookup).
            self.shared_var_names.retain(|_, v| v != name);
        }

        // Prune local vars.
        let dead_locals: Vec<String> = self
            .local_vars
            .iter()
            .filter(|lv| !alive.contains(&lv.name))
            .map(|lv| lv.name.clone())
            .collect();
        for name in &dead_locals {
            eprintln!("chronicle: pruned dead local variable '{name}'");
        }
        self.local_vars.retain(|lv| !dead_locals.contains(&lv.name));
    }

    /// Validate config-defined reactor model against extracted atomics.
    /// Emits warnings for mismatches between config effects and extracted operations.
    pub fn validate_reactor_model(&self) -> Vec<String> {
        let mut warnings = Vec::new();
        let Some(ref reactor_model) = self.protocol.reactor_model else {
            return warnings;
        };
        let actor = &reactor_model.actor;

        // Collect all extracted atomic ops for functions matching this actor.
        let mut extracted_stores: BTreeMap<String, Vec<String>> = BTreeMap::new(); // var -> [values]
        let mut extracted_loads: BTreeSet<String> = BTreeSet::new(); // var names
        let mut extracted_cas: BTreeSet<String> = BTreeSet::new(); // var names

        for step in self.steps {
            if self.protocol.actor_for_function(&step.function_name) != Some(actor) {
                continue;
            }
            Self::collect_extracted_ops(
                &step.actions,
                &mut extracted_stores,
                &mut extracted_loads,
                &mut extracted_cas,
            );
        }

        // Cross-reference each config action's effects against extracted ops.
        for ra in &reactor_model.actions {
            for effect in &ra.effects {
                if let Some((var_with_prime, value)) = effect.split_once('=') {
                    let var = var_with_prime.trim().trim_end_matches('\'').trim();
                    let value = value.trim();

                    // Check if we have an extracted store/CAS for this variable.
                    let has_store = extracted_stores.contains_key(var);
                    let has_cas = extracted_cas.contains(var);
                    let has_load = extracted_loads.contains(var);

                    if !has_store && !has_cas && !has_load {
                        // Variable not found in extraction at all — might be a
                        // cross-crate variable (e.g. data_in_channel from drain).
                        // Only warn if the var is also in shared config (should be extractable).
                        if self.protocol.shared.contains_key(var) {
                            warnings.push(format!(
                                "reactor_model action '{}': effect '{effect}' references '{var}' \
                                 which is in shared config but not found in extracted atomics for actor '{actor}'",
                                ra.name
                            ));
                        }
                    } else if has_store {
                        // Verify the store value matches.
                        if let Some(values) = extracted_stores.get(var) {
                            let tla_value = match value {
                                "TRUE" => "true",
                                "FALSE" => "false",
                                "0" => "0",
                                other => other,
                            };
                            let has_match = values.iter().any(|v| {
                                v == tla_value || v == value
                                    || (value == "FALSE" && v == "false")
                                    || (value == "TRUE" && v == "true")
                            });
                            if !has_match {
                                warnings.push(format!(
                                    "reactor_model action '{}': effect '{effect}' stores {value} to '{var}', \
                                     but extracted stores have values: [{}]",
                                    ra.name,
                                    values.join(", "),
                                ));
                            }
                        }
                    }
                }
            }

            // Check condition references.
            if !ra.condition.is_empty() {
                // Extract variable names from condition (simple heuristic: word before = or /=).
                for word in ra.condition.split_whitespace() {
                    let clean: String = word.chars().filter(|c| c.is_alphanumeric() || *c == '_').collect();
                    if !clean.is_empty()
                        && clean != "TRUE" && clean != "FALSE"
                        && clean.chars().next().map_or(false, |c| c.is_alphabetic())
                    {
                        let has_in_extraction = extracted_loads.contains(&clean)
                            || extracted_stores.contains_key(&clean)
                            || extracted_cas.contains(&clean);
                        let has_in_config = self.protocol.shared.contains_key(&clean)
                            || self.side_effect_vars.contains_key(&clean);
                        if !has_in_extraction && has_in_config {
                            warnings.push(format!(
                                "reactor_model action '{}': condition references '{clean}' \
                                 which is in config but not in extracted atomics for actor '{actor}'",
                                ra.name
                            ));
                        }
                    }
                }
            }
        }

        warnings
    }

    /// Recursively collect extracted atomic operations from StepActions.
    fn collect_extracted_ops(
        actions: &[StepAction],
        stores: &mut BTreeMap<String, Vec<String>>,
        loads: &mut BTreeSet<String>,
        cas_ops: &mut BTreeSet<String>,
    ) {
        for action in actions {
            match action {
                StepAction::AtomicOp { place, method, value, .. } => {
                    let var = sanitize_tla_name(place);
                    match method.as_str() {
                        "store" => {
                            let val = value.as_deref().unwrap_or("unknown").to_string();
                            stores.entry(var).or_default().push(val);
                        }
                        "load" => { loads.insert(var); }
                        "swap" => {
                            let val = value.as_deref().unwrap_or("unknown").to_string();
                            stores.entry(var.clone()).or_default().push(val);
                            loads.insert(var);
                        }
                        "compare_exchange" | "compare_exchange_weak" => {
                            cas_ops.insert(var);
                        }
                        _ => { loads.insert(var); }
                    }
                }
                StepAction::Branch { true_actions, false_actions, .. } => {
                    Self::collect_extracted_ops(true_actions, stores, loads, cas_ops);
                    Self::collect_extracted_ops(false_actions, stores, loads, cas_ops);
                }
                StepAction::InlinedCall { callee_actions, .. } => {
                    Self::collect_extracted_ops(callee_actions, stores, loads, cas_ops);
                }
                StepAction::SideEffect { .. } => {}
            }
        }
    }

    /// Recursively flatten StepActions into FlatActions with sequential PC labels.
    /// Returns the PC label after the last emitted action.
    ///
    /// `exit_pc` is the PC that the last action in this sequence should transition
    /// to. For top-level calls this is "idle"; for InlinedCall contents it's the
    /// next action in the parent chain (or the parent's exit_pc if last).
    fn flatten_actions(
        &mut self,
        actions: &[StepAction],
        actor: &str,
        fn_prefix: &str,
        default_span: &str,
        step_idx: &mut usize,
        entry_pc: &str,
        exit_pc: &str,
    ) -> String {
        let mut current_pc = entry_pc.to_string();

        for (i, action) in actions.iter().enumerate() {
            let is_last = i == actions.len() - 1;

            match action {
                StepAction::AtomicOp {
                    place,
                    atomic_type,
                    method,
                    ordering,
                    has_return,
                    return_label,
                    span,
                    value,
                    ..
                } => {
                    *step_idx += 1;
                    // Generate a descriptive name based on the method.
                    // Use capitalize_snake so "might_block" -> "MightBlock".
                    // Apply var_mapping so "_3" → "timed_out" → "TimedOut".
                    let place_camel = capitalize_snake(&self.map_place_name(place));
                    let method_desc = match method.as_str() {
                        "swap" => format!("Swap{place_camel}"),
                        "load" => format!("Load{place_camel}"),
                        "store" => format!("Store{place_camel}"),
                        "compare_exchange" | "compare_exchange_weak" => {
                            format!("CAS{place_camel}")
                        }
                        "fetch_add" => format!("FetchAdd{place_camel}"),
                        "fetch_sub" => format!("FetchSub{place_camel}"),
                        _ => format!(
                            "{}{}",
                            capitalize(method),
                            place_camel
                        ),
                    };
                    let action_name = format!(
                        "{}{}",
                        capitalize(actor),
                        method_desc
                    );
                    // Disambiguate if needed
                    let action_name = self.disambiguate_action_name(&action_name);

                    let next_pc = if is_last {
                        exit_pc.to_string()
                    } else {
                        let pc = format!("{}_{}", fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(pc.clone());
                        pc
                    };

                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    let tla_var = self.resolve_shared_var_name(place);
                    let tla_type = atomic_type_to_tla(atomic_type);
                    let mut updates = Vec::new();
                    let mut modified = BTreeSet::new();

                    match method.as_str() {
                        "store" => {
                            // Use extracted value if available, otherwise fall back to heuristic.
                            let val = if let Some(extracted) = value {
                                match extracted.as_str() {
                                    "true" => "TRUE".to_string(),
                                    "false" => "FALSE".to_string(),
                                    other => other.to_string(),
                                }
                            } else {
                                store_value_for_bool(
                                    &tla_type,
                                    fn_prefix,
                                    self.shared_var_inits.get(&tla_var).map(|s| s.as_str()),
                                )
                            };
                            updates.push(format!("{tla_var}' = {val}"));
                            modified.insert(tla_var.clone());
                        }
                        "load" => {
                            if *has_return {
                                let local = self.ensure_local_var(
                                    actor,
                                    &format!("saw_{}", self.map_place_name(place)),
                                    &tla_type,
                                );
                                if let Some(label) = return_label {
                                    self.label_to_local
                                        .insert(label.clone(), (local.clone(), tla_type.clone()));
                                }
                                updates.push(format!("{local}' = {tla_var}"));
                                modified.insert(local);
                            }
                        }
                        "swap" => {
                            if *has_return {
                                let local = self.ensure_local_var(
                                    actor,
                                    &format!("was_{}", self.map_place_name(place)),
                                    &tla_type,
                                );
                                if let Some(label) = return_label {
                                    self.label_to_local
                                        .insert(label.clone(), (local.clone(), tla_type.clone()));
                                }
                                updates.push(format!("{local}' = {tla_var}"));
                                modified.insert(local);
                            }
                            // Use extracted value for what's being swapped in.
                            let swap_val = if let Some(extracted) = value {
                                match extracted.as_str() {
                                    "true" => "TRUE".to_string(),
                                    "false" => "FALSE".to_string(),
                                    other => other.to_string(),
                                }
                            } else {
                                swap_value_for_type(&tla_type).to_string()
                            };
                            updates.push(format!("{tla_var}' = {swap_val}"));
                            modified.insert(tla_var.clone());
                        }
                        "compare_exchange" | "compare_exchange_weak" => {
                            // CAS produces a disjunction (success/failure) as a
                            // SINGLE update string so the emitter outputs one `\/`.
                            let expected = default_init_for_type(&tla_type);
                            let new_val = swap_value_for_type(&tla_type);
                            if *has_return {
                                let local = self.ensure_local_var(
                                    actor,
                                    &format!("cas_{}_ok", self.map_place_name(place)),
                                    "BOOLEAN",
                                );
                                if let Some(label) = return_label {
                                    self.label_to_local
                                        .insert(label.clone(), (local.clone(), "BOOLEAN".to_string()));
                                }
                                updates.push(format!(
                                    "\\/  /\\ {tla_var} = {expected}\n\
                                     {s}      /\\ {tla_var}' = {new_val}\n\
                                     {s}      /\\ {local}' = TRUE\n\
                                     {s}\\/  /\\ {tla_var} /= {expected}\n\
                                     {s}      /\\ UNCHANGED {tla_var}\n\
                                     {s}      /\\ {local}' = FALSE",
                                    s = "    "
                                ));
                                modified.insert(local);
                            } else {
                                updates.push(format!(
                                    "\\/  /\\ {tla_var} = {expected} /\\ {tla_var}' = {new_val}\n\
                                     {s}\\/  /\\ {tla_var} /= {expected} /\\ UNCHANGED {tla_var}",
                                    s = "    "
                                ));
                            }
                            modified.insert(tla_var.clone());
                        }
                        "fetch_add" => {
                            if *has_return {
                                let local = self.ensure_local_var(
                                    actor,
                                    &format!("old_{}", self.map_place_name(place)),
                                    &tla_type,
                                );
                                if let Some(label) = return_label {
                                    self.label_to_local
                                        .insert(label.clone(), (local.clone(), tla_type.clone()));
                                }
                                updates.push(format!("{local}' = {tla_var}"));
                                modified.insert(local);
                            }
                            updates.push(format!("{tla_var}' = {tla_var} + 1"));
                            modified.insert(tla_var.clone());
                        }
                        "fetch_sub" => {
                            if *has_return {
                                let local = self.ensure_local_var(
                                    actor,
                                    &format!("old_{}", self.map_place_name(place)),
                                    &tla_type,
                                );
                                if let Some(label) = return_label {
                                    self.label_to_local
                                        .insert(label.clone(), (local.clone(), tla_type.clone()));
                                }
                                updates.push(format!("{local}' = {tla_var}"));
                                modified.insert(local);
                            }
                            updates.push(format!("{tla_var}' = {tla_var} - 1"));
                            modified.insert(tla_var.clone());
                        }
                        _ => {
                            updates.push(format!(
                                "\\* TODO: unhandled atomic method `{method}` on `{tla_var}`"
                            ));
                        }
                    }

                    let comment = format!(
                        "{}.{}({ordering}) on `{place}`  [{}]",
                        atomic_type, method, span
                    );

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_pc.clone(),
                        actor: actor.to_string(),
                        updates,
                        modified_vars: modified,
                        comment,
                        branch_guard: None,
                    });

                    current_pc = next_pc;
                }

                StepAction::SideEffect {
                    description,
                    callee,
                    span,
                    ..
                } => {
                    *step_idx += 1;
                    let action_name = self.disambiguate_action_name(&format!(
                        "{}{}",
                        capitalize(actor),
                        capitalize_snake(description)
                    ));

                    let next_pc = if is_last {
                        exit_pc.to_string()
                    } else {
                        let pc = format!("{}_{}", fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(pc.clone());
                        pc
                    };

                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    let mut updates = Vec::new();
                    let mut modified = BTreeSet::new();

                    // Look up side-effect mapping in protocol config.
                    if let Some(se_config) = self.protocol.side_effects.get(description) {
                        let var = &se_config.var;
                        let effect = &se_config.effect;
                        if effect.starts_with('+') {
                            let delta = effect.trim_start_matches('+');
                            updates.push(format!("{var}' = {var} + {delta}"));
                        } else if effect.starts_with('-') {
                            let delta = effect.trim_start_matches('-');
                            updates.push(format!("{var}' = {var} - {delta}"));
                        } else {
                            updates.push(format!("{var}' = {effect}"));
                        }
                        modified.insert(var.clone());
                    } else {
                        updates.push(format!(
                            "TRUE  \\* side-effect: {description} (unmapped, callee: {callee})"
                        ));
                    }

                    let comment = format!("{description}  [{span}]");

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_pc.clone(),
                        actor: actor.to_string(),
                        updates,
                        modified_vars: modified,
                        comment,
                        branch_guard: None,
                    });

                    current_pc = next_pc;
                }

                StepAction::Branch {
                    condition,
                    source_label,
                    true_actions,
                    false_actions,
                    ..
                } => {
                    *step_idx += 1;
                    // After the branch, both arms converge to the same next PC.
                    let converge_pc = if is_last {
                        exit_pc.to_string()
                    } else {
                        let pc = format!("{}_{}", fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(pc.clone());
                        pc
                    };

                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    // Resolve the source_label to the local variable it refers to,
                    // so we can generate a real TLA+ guard (Bug 5 fix).
                    let guard_local_info = source_label
                        .as_ref()
                        .and_then(|lbl| self.label_to_local.get(lbl))
                        .cloned();

                    let true_guard = build_branch_guard(
                        condition,
                        true,
                        guard_local_info.as_ref(),
                    );
                    let false_guard = build_branch_guard(
                        condition,
                        false,
                        guard_local_info.as_ref(),
                    );

                    // True branch actions.
                    if !true_actions.is_empty() {
                        let mut true_step = *step_idx;
                        let true_entry_pc = format!("{}_{}_true", fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(true_entry_pc.clone());

                        // Branch-true guard action: transitions from current_pc to true_entry_pc.
                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchTrue_{}",
                            capitalize(actor),
                            step_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: true_entry_pc.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is TRUE"),
                            branch_guard: Some(true_guard.clone()),
                        });

                        let _true_end = self.flatten_actions(
                            true_actions,
                            actor,
                            &format!("{fn_prefix}_t{step_idx}"),
                            default_span,
                            &mut true_step,
                            &true_entry_pc,
                            &converge_pc,
                        );
                    } else {
                        // Empty true branch: just a PC transition with guard.
                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchTrue_{}",
                            capitalize(actor),
                            step_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: converge_pc.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is TRUE (no-op)"),
                            branch_guard: Some(true_guard.clone()),
                        });
                    }

                    // False branch actions.
                    if !false_actions.is_empty() {
                        let mut false_step = *step_idx;
                        let false_entry_pc = format!("{}_{}_false", fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(false_entry_pc.clone());

                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchFalse_{}",
                            capitalize(actor),
                            step_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: false_entry_pc.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is FALSE"),
                            branch_guard: Some(false_guard.clone()),
                        });

                        let _false_end = self.flatten_actions(
                            false_actions,
                            actor,
                            &format!("{fn_prefix}_f{step_idx}"),
                            default_span,
                            &mut false_step,
                            &false_entry_pc,
                            &converge_pc,
                        );
                    } else {
                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchFalse_{}",
                            capitalize(actor),
                            step_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: converge_pc.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is FALSE (no-op)"),
                            branch_guard: Some(false_guard.clone()),
                        });
                    }

                    current_pc = converge_pc;
                }

                StepAction::InlinedCall {
                    callee_actions,
                    callee_name,
                    ..
                } => {
                    // Recursively flatten the callee's actions inline.
                    // This splices the callee's atomics/side-effects/branches
                    // into the caller's action sequence at this call site.
                    let callee_prefix = format!(
                        "{}_{}",
                        fn_prefix,
                        short_function_name(callee_name)
                    );
                    // Compute the exit PC for the inlined callee: if this
                    // InlinedCall is the last action in the parent sequence,
                    // use the parent's exit_pc. Otherwise, generate a chaining
                    // PC for the next action in the parent sequence.
                    let callee_exit = if is_last {
                        exit_pc.to_string()
                    } else {
                        *step_idx += 1;
                        let pc = format!("{}_{}", fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(pc.clone());
                        pc
                    };
                    current_pc = self.flatten_actions(
                        callee_actions,
                        actor,
                        &callee_prefix,
                        default_span,
                        step_idx,
                        &current_pc,
                        &callee_exit,
                    );
                    // After flattening, current_pc should be callee_exit.
                    // Override in case the inner flatten returned something else.
                    current_pc = callee_exit;
                }
            }
        }

        current_pc
    }

    /// Ensure a local variable exists for the given actor; return its sanitized TLA+ name.
    fn ensure_local_var(&mut self, actor: &str, base_name: &str, tla_type: &str) -> String {
        // Sanitize the name: strip any non-alphanumeric/underscore characters.
        let clean_name: String = base_name
            .chars()
            .filter(|c| c.is_alphanumeric() || *c == '_')
            .collect();
        let clean_name = if clean_name.is_empty() {
            "local_var".to_string()
        } else {
            clean_name
        };

        // Check if it already exists.
        for lv in &self.local_vars {
            if lv.actor == actor && lv.name == clean_name {
                return lv.name.clone();
            }
        }
        let init = default_init_for_type(tla_type);
        self.local_vars.push(LocalVar {
            name: clean_name.clone(),
            tla_type: tla_type.to_string(),
            init,
            actor: actor.to_string(),
        });
        clean_name
    }

    /// Resolve a place path to its TLA+ shared variable name.
    fn resolve_shared_var_name(&self, place: &str) -> String {
        // Try exact match first, then normalized.
        if let Some(name) = self.shared_var_names.get(place) {
            return name.clone();
        }
        let normalized = normalize_place(place);
        if let Some(name) = self.shared_var_names.get(&normalized) {
            return name.clone();
        }
        // Fall back to last segment.
        place_to_tla_name(place)
    }

    /// Map a MIR place to a logical name for use in local variable naming.
    /// Applies sanitize_tla_name then var_mapping lookup.
    fn map_place_name(&self, place: &str) -> String {
        let raw = sanitize_tla_name(place);
        self.protocol
            .var_mapping
            .get(&raw)
            .cloned()
            .unwrap_or(raw)
    }

    /// Produce a unique action name by appending a numeric suffix if needed.
    fn disambiguate_action_name(&self, base: &str) -> String {
        let exists = self.actions.iter().any(|a| a.name == base);
        if !exists {
            return base.to_string();
        }
        let mut n = 2;
        loop {
            let candidate = format!("{base}_{n}");
            if !self.actions.iter().any(|a| a.name == candidate) {
                return candidate;
            }
            n += 1;
        }
    }

    // -------------------------------------------------------------------
    // Emission pass: produce the TLA+ text
    // -------------------------------------------------------------------

    fn emit(&self) -> String {
        let mut out = String::with_capacity(8192);

        self.emit_header(&mut out);
        self.emit_constants(&mut out);
        self.emit_variables(&mut out);
        self.emit_type_ok(&mut out);
        self.emit_actions(&mut out);
        self.emit_init(&mut out);
        self.emit_next(&mut out);
        self.emit_fairness(&mut out);
        self.emit_spec(&mut out);
        self.emit_properties(&mut out);

        out.push_str("====\n");
        out
    }

    fn emit_header(&self, out: &mut String) {
        let _ = writeln!(out, "---- MODULE {}_Concurrent ----", self.protocol.name);
        let _ = writeln!(
            out,
            "\\* Auto-generated concurrent TLA+ specification from MIR extraction."
        );
        let _ = writeln!(out, "\\* DO NOT EDIT — regenerate from source.");
        let _ = writeln!(out, "\\*");
        let _ = writeln!(out, "\\* Protocol: {}", self.protocol.name);
        // Emit source locations from included (deduplicated) steps.
        for step in self.steps {
            if self.included_functions.contains(&step.function_name) {
                let _ = writeln!(
                    out,
                    "\\* Source: {} [{}]",
                    step.function_name, step.span
                );
            }
        }
        let _ = writeln!(out);
        let _ = writeln!(out, "EXTENDS Naturals, FiniteSets");
        let _ = writeln!(out);
    }

    fn emit_constants(&self, out: &mut String) {
        if self.protocol.constants.is_empty() && self.multi_instance_actors.is_empty() {
            return;
        }

        // Collect constant names (comments go on preceding lines to avoid \* parsing issues).
        let mut names = Vec::new();
        for (name, default) in &self.protocol.constants {
            let _ = writeln!(out, "\\* {name} default: {default}");
            names.push(name.clone());
        }
        // Multi-instance actor counts become constants if they reference a name.
        for (_, instances) in &self.multi_instance_actors {
            if instances != "1" && !instances.chars().all(|c| c.is_ascii_digit()) {
                if !self.protocol.constants.contains_key(instances) && !names.contains(instances) {
                    names.push(instances.clone());
                }
            }
        }
        let _ = write!(out, "CONSTANTS\n  ");
        let _ = writeln!(out, "{}", names.join(",\n  "));
        let _ = writeln!(out);

        // Emit instance sets for multi-instance actors.
        for (actor, instances) in &self.multi_instance_actors {
            let set_name = capitalize(actor);
            let set_name = format!("{set_name}s");
            if instances.chars().all(|c| c.is_ascii_digit()) {
                let _ = writeln!(out, "{set_name} == 1..{instances}");
            } else {
                let _ = writeln!(out, "{set_name} == 1..{instances}");
            }
        }
        if !self.multi_instance_actors.is_empty() {
            let _ = writeln!(out);
        }
    }

    fn emit_variables(&self, out: &mut String) {
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out, "\\* Variables");
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out);
        let _ = writeln!(out, "VARIABLES");

        let all_vars = self.all_variable_names();
        for (i, (name, comment)) in all_vars.iter().enumerate() {
            let comma = if i + 1 < all_vars.len() { "," } else { "" };
            let _ = writeln!(out, "  {name}{comma}  \\* {comment}");
        }
        let _ = writeln!(out);

        // vars tuple
        let var_names: Vec<&str> = all_vars.iter().map(|(n, _)| n.as_str()).collect();
        let _ = writeln!(out, "vars == <<{}>>", var_names.join(", "));
        let _ = writeln!(out);
    }

    fn emit_type_ok(&self, out: &mut String) {
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out, "\\* Type invariant");
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out);
        let _ = writeln!(out, "TypeOK ==");

        // Shared variables.
        for (name, tla_type) in &self.shared_var_types {
            let _ = writeln!(out, "  /\\ {name} \\in {tla_type}");
        }

        // Side-effect variables from protocol config.
        for (se_name, se_config) in &self.protocol.shared {
            if !self.shared_var_types.contains_key(se_name) {
                let _ = writeln!(out, "  /\\ {se_name} \\in {}", se_config.tla_type);
            }
        }

        // Per-actor PCs.
        for (actor, pc_states) in &self.actor_pc_states {
            let pc_var = format!("{actor}_pc");
            let states_str = pc_states
                .iter()
                .map(|s| format!("\"{s}\""))
                .collect::<Vec<_>>()
                .join(", ");

            if let Some(_instances_const) = self.multi_instance_actors.get(actor) {
                let set_name = format!("{}s", capitalize(actor));
                let _ = writeln!(
                    out,
                    "  /\\ {pc_var} \\in [{set_name} -> {{{states_str}}}]"
                );
            } else {
                let _ = writeln!(out, "  /\\ {pc_var} \\in {{{states_str}}}");
            }
        }

        // Per-actor local variables.
        for lv in &self.local_vars {
            if let Some(_) = self.multi_instance_actors.get(&lv.actor) {
                let set_name = format!("{}s", capitalize(&lv.actor));
                let _ = writeln!(
                    out,
                    "  /\\ {} \\in [{set_name} -> {}]",
                    lv.name, lv.tla_type
                );
            } else {
                let _ = writeln!(out, "  /\\ {} \\in {}", lv.name, lv.tla_type);
            }
        }

        let _ = writeln!(out);
    }

    fn emit_init(&self, out: &mut String) {
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out, "\\* Initial state");
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out);
        let _ = writeln!(out, "Init ==");

        // Shared variables.
        for (name, init) in &self.shared_var_inits {
            let _ = writeln!(out, "  /\\ {name} = {init}");
        }

        // Side-effect variables from protocol config (that have their own shared entry).
        for (se_name, se_config) in &self.protocol.shared {
            if !self.shared_var_inits.contains_key(se_name) {
                let _ = writeln!(out, "  /\\ {se_name} = {}", se_config.init);
            }
        }

        // Per-actor PCs.
        for (actor, _) in &self.actor_pc_states {
            let pc_var = format!("{actor}_pc");
            if let Some(_) = self.multi_instance_actors.get(actor) {
                let set_name = format!("{}s", capitalize(actor));
                let _ = writeln!(
                    out,
                    "  /\\ {pc_var} = [p \\in {set_name} |-> \"idle\"]"
                );
            } else {
                let _ = writeln!(out, "  /\\ {pc_var} = \"idle\"");
            }
        }

        // Per-actor local variables.
        for lv in &self.local_vars {
            if let Some(_) = self.multi_instance_actors.get(&lv.actor) {
                let set_name = format!("{}s", capitalize(&lv.actor));
                let _ = writeln!(
                    out,
                    "  /\\ {} = [p \\in {set_name} |-> {}]",
                    lv.name, lv.init
                );
            } else {
                let _ = writeln!(out, "  /\\ {} = {}", lv.name, lv.init);
            }
        }

        let _ = writeln!(out);
    }

    fn emit_actions(&self, out: &mut String) {
        // Group actions by actor for readability.
        let mut by_actor: BTreeMap<&str, Vec<&FlatAction>> = BTreeMap::new();
        for action in &self.actions {
            by_actor
                .entry(&action.actor)
                .or_default()
                .push(action);
        }

        let all_var_names: Vec<String> =
            self.all_variable_names().into_iter().map(|(n, _)| n).collect();

        for (actor, actor_actions) in &by_actor {
            let _ = writeln!(
                out,
                "\\* -----------------------------------------------------------------------"
            );
            let _ = writeln!(out, "\\* {actor} actions");
            let _ = writeln!(
                out,
                "\\* -----------------------------------------------------------------------"
            );
            let _ = writeln!(out);

            let is_multi = self.multi_instance_actors.contains_key(*actor);
            let pc_var = format!("{actor}_pc");

            for action in actor_actions {
                // Comment with source info.
                let _ = writeln!(out, "\\* {}", action.comment);

                // Action signature.
                if is_multi {
                    let _ = writeln!(out, "{}(p) ==", action.name);
                } else {
                    let _ = writeln!(out, "{} ==", action.name);
                }

                // PC guard.
                if is_multi {
                    let _ = writeln!(
                        out,
                        "  /\\ {pc_var}[p] = \"{}\"",
                        action.pc_guard
                    );
                } else {
                    let _ = writeln!(out, "  /\\ {pc_var} = \"{}\"", action.pc_guard);
                }

                // Branch guard (if any).
                if let Some(ref guard) = action.branch_guard {
                    if is_multi {
                        // Replace bare local var references with [p] indexing.
                        let guard = self.parameterize_guard(guard, actor);
                        let _ = writeln!(out, "  /\\ {guard}");
                    } else {
                        let _ = writeln!(out, "  /\\ {guard}");
                    }
                }

                // State updates.
                for update in &action.updates {
                    if is_multi {
                        let update = self.parameterize_update(update, actor);
                        let _ = writeln!(out, "  /\\ {update}");
                    } else {
                        let _ = writeln!(out, "  /\\ {update}");
                    }
                }

                // PC advance.
                if is_multi {
                    let _ = writeln!(
                        out,
                        "  /\\ {pc_var}' = [{pc_var} EXCEPT ![p] = \"{}\"]",
                        action.pc_next
                    );
                } else {
                    let _ = writeln!(out, "  /\\ {pc_var}' = \"{}\"", action.pc_next);
                }

                // UNCHANGED for all variables not modified.
                let unchanged = self.compute_unchanged(action, &all_var_names);
                if !unchanged.is_empty() {
                    let _ = writeln!(out, "  /\\ UNCHANGED <<{}>>", unchanged.join(", "));
                }

                let _ = writeln!(out);
            }
        }
    }

    fn emit_next(&self, out: &mut String) {
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out, "\\* Next-state relation");
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out);

        // Per-actor composite actions.
        let mut by_actor: BTreeMap<&str, Vec<&FlatAction>> = BTreeMap::new();
        for action in &self.actions {
            by_actor
                .entry(&action.actor)
                .or_default()
                .push(action);
        }

        for (actor, actor_actions) in &by_actor {
            let is_multi = self.multi_instance_actors.contains_key(*actor);
            let composite = format!("{}Action", capitalize(actor));

            if is_multi {
                let _ = writeln!(out, "{composite}(p) ==");
            } else {
                let _ = writeln!(out, "{composite} ==");
            }

            for (i, action) in actor_actions.iter().enumerate() {
                let prefix = if i == 0 { "  " } else { "  " };
                let disj = if i == 0 { "\\/" } else { "\\/" };
                if is_multi {
                    let _ = writeln!(out, "{prefix}{disj} {}(p)", action.name);
                } else {
                    let _ = writeln!(out, "{prefix}{disj} {}", action.name);
                }
            }
            let _ = writeln!(out);
        }

        // Next.
        let _ = writeln!(out, "Next ==");
        let mut first = true;
        for (actor, _) in &by_actor {
            let composite = format!("{}Action", capitalize(actor));
            let is_multi = self.multi_instance_actors.contains_key(*actor);
            let prefix = if first { "  " } else { "  " };
            let disj = if first { "\\/" } else { "\\/" };
            first = false;

            if is_multi {
                let set_name = format!("{}s", capitalize(actor));
                let _ = writeln!(
                    out,
                    "{prefix}{disj} \\E p \\in {set_name} : {composite}(p)"
                );
            } else {
                let _ = writeln!(out, "{prefix}{disj} {composite}");
            }
        }
        let _ = writeln!(out);
    }

    fn emit_fairness(&self, out: &mut String) {
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(
            out,
            "\\* Fairness — weak fairness on all actions (needed for liveness)"
        );
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out);
        let _ = writeln!(out, "Fairness ==");

        let mut by_actor: BTreeMap<&str, Vec<&FlatAction>> = BTreeMap::new();
        for action in &self.actions {
            by_actor
                .entry(&action.actor)
                .or_default()
                .push(action);
        }

        let mut first_line = true;
        for (actor, actor_actions) in &by_actor {
            let is_multi = self.multi_instance_actors.contains_key(*actor);

            if is_multi {
                let set_name = format!("{}s", capitalize(actor));
                let conj = if first_line { "/\\" } else { "/\\" };
                let _ = writeln!(out, "  {conj} \\A p \\in {set_name} :");
                for action in actor_actions {
                    let _ = writeln!(
                        out,
                        "       /\\ WF_vars({}(p))",
                        action.name
                    );
                }
                first_line = false;
            } else {
                for action in actor_actions {
                    let conj = if first_line { "/\\" } else { "/\\" };
                    let _ = writeln!(
                        out,
                        "  {conj} WF_vars({})",
                        action.name
                    );
                    first_line = false;
                }
            }
        }
        let _ = writeln!(out);
    }

    fn emit_spec(&self, out: &mut String) {
        let _ = writeln!(out, "Spec == Init /\\ [][Next]_vars /\\ Fairness");
        let _ = writeln!(out);
    }

    fn emit_properties(&self, out: &mut String) {
        if self.protocol.properties.is_empty() {
            return;
        }

        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out, "\\* Properties");
        let _ = writeln!(
            out,
            "\\* -----------------------------------------------------------------------"
        );
        let _ = writeln!(out);

        for (name, formula) in &self.protocol.properties {
            let _ = writeln!(out, "{name} == {formula}");
            let _ = writeln!(out);
        }
    }

    // -------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------

    /// Collect all TLA+ variable names with comments, in declaration order.
    fn all_variable_names(&self) -> Vec<(String, String)> {
        let mut vars = Vec::new();

        // Shared atomic variables.
        for (name, tla_type) in &self.shared_var_types {
            vars.push((name.clone(), format!("{tla_type} -- shared atomic")));
        }

        // Side-effect variables from protocol config (that are not already shared vars).
        for (se_name, se_config) in &self.protocol.shared {
            if !self.shared_var_types.contains_key(se_name) {
                vars.push((
                    se_name.clone(),
                    format!("{} -- auxiliary", se_config.tla_type),
                ));
            }
        }

        // Per-actor PCs.
        for (actor, _) in &self.actor_pc_states {
            let pc_var = format!("{actor}_pc");
            let comment = format!("{actor} program counter");
            vars.push((pc_var, comment));
        }

        // Per-actor local variables.
        for lv in &self.local_vars {
            vars.push((
                lv.name.clone(),
                format!("{} -- {}'s local", lv.tla_type, lv.actor),
            ));
        }

        vars
    }

    /// Compute the UNCHANGED list for an action.
    fn compute_unchanged(&self, action: &FlatAction, all_vars: &[String]) -> Vec<String> {
        let pc_var = format!("{}_pc", action.actor);
        let mut unchanged = Vec::new();
        for var in all_vars {
            // The PC var for this actor is always modified (via the pc advance).
            if *var == pc_var {
                continue;
            }
            // Check if this var is in the modified set.
            if action.modified_vars.contains(var) {
                continue;
            }
            // For multi-instance actors, local vars belonging to this actor are
            // modified via EXCEPT, so they appear in modified_vars.
            unchanged.push(var.clone());
        }
        unchanged
    }

    /// For multi-instance actors, replace bare local variable references
    /// with `var[p]` indexing in guard expressions.
    fn parameterize_guard(&self, guard: &str, actor: &str) -> String {
        let mut result = guard.to_string();
        for lv in &self.local_vars {
            if lv.actor == actor {
                // Replace `var_name =` with `var_name[p] =` etc.
                let bare = &lv.name;
                let indexed = format!("{bare}[p]");
                result = result.replace(bare, &indexed);
            }
        }
        result
    }

    /// For multi-instance actors, rewrite update expressions to use EXCEPT notation
    /// for local variables belonging to this actor.
    fn parameterize_update(&self, update: &str, actor: &str) -> String {
        let mut result = update.to_string();
        for lv in &self.local_vars {
            if lv.actor == actor {
                let bare = &lv.name;
                // Replace `var' = expr` with `var' = [var EXCEPT ![p] = expr]`
                let assign_pattern = format!("{bare}' = ");
                if let Some(pos) = result.find(&assign_pattern) {
                    let rhs_start = pos + assign_pattern.len();
                    let rhs = &result[rhs_start..];
                    result = format!(
                        "{bare}' = [{bare} EXCEPT ![p] = {rhs}]"
                    );
                    return result;
                }
                // Replace bare reads with `var[p]`
                result = result.replace(
                    &format!("= {bare}"),
                    &format!("= {bare}[p]"),
                );
            }
        }
        result
    }
}

// ---------------------------------------------------------------------------
// Pure helper functions
// ---------------------------------------------------------------------------

/// Sanitize a MIR place description into a valid TLA+ identifier.
///
/// TLA+ identifiers can only contain alphanumeric characters and underscores.
/// MIR places contain dereferences `(*...)`, local prefixes `_N.`, dots, and
/// `self_` prefixes that must all be stripped.
///
/// Examples:
///   `(*_4).pending`                -> `pending`
///   `(*(*(*_8).might_block))`      -> `might_block`
///   `(*self).wakeup_flag`          -> `wakeup_flag`
///   `inner.might_block`            -> `might_block`
/// Collect callee names from InlinedCall actions (recursive).
fn collect_inlined_callees(actions: &[StepAction]) -> Vec<String> {
    let mut callees = Vec::new();
    for action in actions {
        match action {
            StepAction::InlinedCall {
                callee_name,
                callee_actions,
                ..
            } => {
                callees.push(callee_name.clone());
                callees.extend(collect_inlined_callees(callee_actions));
            }
            StepAction::Branch {
                true_actions,
                false_actions,
                ..
            } => {
                callees.extend(collect_inlined_callees(true_actions));
                callees.extend(collect_inlined_callees(false_actions));
            }
            _ => {}
        }
    }
    callees
}

///   `self.inner.pending`           -> `pending`
///   `(*_3)`                        -> `_3` (degenerate, but valid)
///   `saw_might_block))`            -> `saw_might_block`
fn sanitize_tla_name(place: &str) -> String {
    let mut s = place.trim().to_string();

    // Strip all `(*...)` dereference wrappers, iteratively from outside in.
    // e.g. `(*(*(*_8).might_block))` -> `(*(*_8).might_block)` -> `(*_8).might_block` -> `_8.might_block`
    loop {
        let trimmed = s.trim();
        if trimmed.starts_with("(*") && trimmed.ends_with(')') {
            // Remove outer `(*` and trailing `)`
            s = trimmed[2..trimmed.len() - 1].to_string();
        } else {
            break;
        }
    }

    // Strip `self.` and `self_` prefix.
    let s = s.strip_prefix("self.").unwrap_or(&s);
    let s = s.strip_prefix("self_").unwrap_or(s);

    // Strip `_N.` local variable prefixes (e.g. `_3.`, `_8.`).
    let s = if let Some(pos) = s.find('.') {
        let prefix = &s[..pos];
        if prefix.starts_with('_') && prefix[1..].chars().all(|c| c.is_ascii_digit()) {
            &s[pos + 1..]
        } else {
            s
        }
    } else {
        s
    };

    // Take last dot-separated segment (e.g. `inner.pending` -> `pending`).
    let s = if let Some(pos) = s.rfind('.') {
        &s[pos + 1..]
    } else {
        s
    };

    // Replace dots with underscores and remove any remaining non-alphanumeric/underscore chars.
    let s = s.replace('.', "_");
    let sanitized: String = s.chars().filter(|c| c.is_alphanumeric() || *c == '_').collect();

    if sanitized.is_empty() {
        "v_unnamed".to_string()
    } else if sanitized.starts_with(|c: char| !c.is_ascii_alphabetic()) {
        // TLA+ identifiers must start with a letter
        if sanitized.starts_with('_') {
            format!("v{sanitized}")
        } else {
            format!("v_{sanitized}")
        }
    } else {
        sanitized
    }
}

/// Legacy alias — all call sites now use `sanitize_tla_name`.
fn place_to_tla_name(place: &str) -> String {
    sanitize_tla_name(place)
}

/// Normalize a place path by stripping dereferences and self prefixes.
/// Used to match MIR place descriptions against shared_var_names keys.
fn normalize_place(place: &str) -> String {
    let mut s = place.trim().to_string();
    // Strip dereference wrappers.
    loop {
        let trimmed = s.trim();
        if trimmed.starts_with("(*") && trimmed.ends_with(')') {
            s = trimmed[2..trimmed.len() - 1].to_string();
        } else {
            break;
        }
    }
    let s = s.strip_prefix("self.").unwrap_or(&s).to_string();
    let s = s.strip_prefix("self_").unwrap_or(&s).to_string();
    // Strip `_N.` local var prefix.
    if let Some(pos) = s.find('.') {
        let prefix = &s[..pos];
        if prefix.starts_with('_') && prefix[1..].chars().all(|c| c.is_ascii_digit()) {
            return s[pos + 1..].to_string();
        }
    }
    s
}

/// Infer TLA+ type and initial value for a side-effect variable from its
/// effect expression. Returns `(tla_type, init)`.
///
/// `+1`, `-1`, `+N` -> `("Nat", "0")` (counter)
/// `TRUE` -> `("BOOLEAN", "FALSE")` (flag that gets set)
/// `FALSE` -> `("BOOLEAN", "FALSE")` (flag that gets cleared)
/// `0` -> `("Nat", "0")` (reset)
fn infer_side_effect_type(effect: &str) -> (String, String) {
    let eff = effect.trim();
    if eff == "TRUE" || eff == "FALSE" {
        ("BOOLEAN".to_string(), "FALSE".to_string())
    } else if eff.starts_with('+') || eff.starts_with('-') || eff.parse::<i64>().is_ok() {
        ("Nat".to_string(), "0".to_string())
    } else {
        // Default: treat as boolean.
        ("BOOLEAN".to_string(), "FALSE".to_string())
    }
}

/// Map Rust atomic types to TLA+ types.
fn atomic_type_to_tla(atomic_type: &str) -> String {
    match atomic_type {
        "AtomicBool" => "BOOLEAN".to_string(),
        "AtomicU8" | "AtomicU16" | "AtomicU32" | "AtomicU64" | "AtomicUsize" => "Nat".to_string(),
        "AtomicI8" | "AtomicI16" | "AtomicI32" | "AtomicI64" | "AtomicIsize" => "Int".to_string(),
        _ => "Nat".to_string(),
    }
}

/// Default initial value for a TLA+ type.
fn default_init_for_type(tla_type: &str) -> String {
    match tla_type {
        "BOOLEAN" => "FALSE".to_string(),
        "Nat" => "0".to_string(),
        "Int" => "0".to_string(),
        _ => {
            // If it looks like a range "0..MAX_DATA", init to 0.
            if tla_type.contains("..") {
                "0".to_string()
            } else {
                "FALSE".to_string()
            }
        }
    }
}

/// Determine the store value for an atomic store, using heuristics.
///
/// For BOOLEAN stores, since we cannot extract the literal MIR argument:
/// - If the function name contains "clear" or "reset", store FALSE (clearing a flag).
/// - Otherwise, if we know the variable's init value, store the OPPOSITE
///   (the common pattern: `might_block.store(true)` sets a flag whose init is FALSE).
/// - Fallback: store FALSE (the `store(false)` / clear pattern is more common
///   than `store(true)` for boolean flags; `swap(true)` handles the set-true path).
fn store_value_for_bool(tla_type: &str, fn_name: &str, init_value: Option<&str>) -> String {
    match tla_type {
        "BOOLEAN" => {
            let fn_lower = fn_name.to_lowercase();
            if fn_lower.contains("clear") || fn_lower.contains("reset") {
                "FALSE".to_string()
            } else if let Some(init) = init_value {
                // Store the opposite of the init value: setting a flag that starts FALSE.
                if init == "FALSE" {
                    "TRUE".to_string()
                } else {
                    "FALSE".to_string()
                }
            } else {
                "FALSE".to_string()
            }
        }
        _ => "0".to_string(),
    }
}

/// Default swap-in value for a type. For BOOLEAN, swap(true) -> TRUE.
fn swap_value_for_type(tla_type: &str) -> &'static str {
    match tla_type {
        "BOOLEAN" => "TRUE",
        _ => "1",
    }
}

/// Capitalize the first character of a string.
fn capitalize(s: &str) -> String {
    let mut chars = s.chars();
    match chars.next() {
        None => String::new(),
        Some(c) => {
            let mut result = c.to_uppercase().to_string();
            result.extend(chars);
            result
        }
    }
}

/// Convert a snake_case or dotted name to CamelCase.
/// "channel.send" -> "ChannelSend", "swap_pending" -> "SwapPending"
fn capitalize_snake(s: &str) -> String {
    s.split(|c: char| c == '_' || c == '.')
        .filter(|part| !part.is_empty())
        .map(capitalize)
        .collect()
}

/// Shorten a fully-qualified function name to its last segment.
/// "crate::module::ChannelNotifier::notify" -> "notify"
fn short_function_name(name: &str) -> String {
    name.rsplit("::")
        .next()
        .unwrap_or(name)
        .to_string()
}

/// Build a TLA+ guard expression for a branch.
///
/// `condition` is the human-readable condition from MIR, e.g. `"atomic_0_swap == 0"`.
/// `is_true_branch` selects the value-match (true) or otherwise (false) arm.
/// `local_info` is `Some((local_var_name, tla_type))` when we resolved the
/// `source_label` to the local variable created for that atomic return value.
///
/// For AtomicBool: MIR SwitchInt value 0 = FALSE, 1 = TRUE.
/// The true branch matches the explicit value; the false branch is the negation.
fn build_branch_guard(
    condition: &str,
    is_true_branch: bool,
    local_info: Option<&(String, String)>,
) -> String {
    // Try to parse "label == values" format.
    if let Some((_label, values_str)) = condition.split_once(" == ") {
        let values: Vec<&str> = values_str.split('|').collect();
        let is_bool_values = values.iter().all(|v| *v == "0" || *v == "1");

        if let Some((local_var, tla_type)) = local_info {
            if tla_type == "BOOLEAN" && is_bool_values && values.len() == 1 {
                // Map MIR SwitchInt value to TLA+ boolean.
                let val = values[0];
                let tla_val = if val == "0" { "FALSE" } else { "TRUE" };
                if is_true_branch {
                    return format!("{local_var} = {tla_val}");
                } else {
                    let negated = if tla_val == "TRUE" { "FALSE" } else { "TRUE" };
                    return format!("{local_var} = {negated}");
                }
            }

            // Numeric types: compare directly.
            if values.len() == 1 {
                let val = values[0];
                if is_true_branch {
                    return format!("{local_var} = {val}");
                } else {
                    return format!("{local_var} /= {val}");
                }
            }

            // Multiple values: disjunction for true, conjunction of negations for false.
            if is_true_branch {
                let disj: Vec<String> = values
                    .iter()
                    .map(|v| {
                        if tla_type == "BOOLEAN" {
                            let tv = if *v == "0" { "FALSE" } else { "TRUE" };
                            format!("{local_var} = {tv}")
                        } else {
                            format!("{local_var} = {v}")
                        }
                    })
                    .collect();
                return format!("({})", disj.join(" \\/ "));
            } else {
                let conj: Vec<String> = values
                    .iter()
                    .map(|v| {
                        if tla_type == "BOOLEAN" {
                            let tv = if *v == "0" { "FALSE" } else { "TRUE" };
                            format!("{local_var} /= {tv}")
                        } else {
                            format!("{local_var} /= {v}")
                        }
                    })
                    .collect();
                return format!("({})", conj.join(" /\\ "));
            }
        }

        // No local_info resolved — fall through to comment-style guard.
    }

    // Fallback: emit as a TLA+ comment (the guard is not enforceable).
    if is_true_branch {
        format!("\\* branch: {condition}")
    } else {
        format!("\\* branch: NOT ({condition})")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    #[test]
    fn test_place_to_tla_name() {
        assert_eq!(place_to_tla_name("inner.pending"), "pending");
        assert_eq!(place_to_tla_name("(*self).inner.might_block"), "might_block");
        assert_eq!(place_to_tla_name("self.inner.pending"), "pending");
        assert_eq!(place_to_tla_name("counter"), "counter");
    }

    #[test]
    fn test_capitalize_snake() {
        assert_eq!(capitalize_snake("channel.send"), "ChannelSend");
        assert_eq!(capitalize_snake("swap_pending"), "SwapPending");
        assert_eq!(capitalize_snake("fd.write"), "FdWrite");
    }

    #[test]
    fn test_atomic_type_to_tla() {
        assert_eq!(atomic_type_to_tla("AtomicBool"), "BOOLEAN");
        assert_eq!(atomic_type_to_tla("AtomicU64"), "Nat");
        assert_eq!(atomic_type_to_tla("AtomicI32"), "Int");
    }

    #[test]
    fn test_short_function_name() {
        assert_eq!(
            short_function_name("crate::module::Struct::method"),
            "method"
        );
        assert_eq!(short_function_name("notify"), "notify");
    }

    #[test]
    fn test_generate_minimal_spec() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{ActorConfig, Protocol, SharedVarConfig, SideEffectConfig};

        let steps = vec![
            ProtocolStep {
                function_name: "transport::ChannelNotifier::notify".to_string(),
                function_def_id: "transport::ChannelNotifier::notify".to_string(),
                actions: vec![
                    StepAction::SideEffect {
                        description: "channel.send".to_string(),
                        callee: "crossbeam_channel::Sender::send".to_string(),
                        bb: 0,
                        span: "src/cq/handler.rs:600".to_string(),
                    },
                    StepAction::AtomicOp {
                        place: "self.inner.pending".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "swap".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: None,
                        has_return: true,
                        return_label: Some("atomic_0_swap".to_string()),
                        bb: 5,
                        span: "src/cq/handler.rs:609".to_string(),
                    },
                    StepAction::AtomicOp {
                        place: "self.inner.might_block".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "load".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: None,
                        has_return: true,
                        return_label: Some("atomic_1_load".to_string()),
                        bb: 10,
                        span: "src/cq/handler.rs:612".to_string(),
                    },
                ],
                self_type: Some("transport::ChannelNotifier".to_string()),
                span: "src/cq/handler.rs:595-620".to_string(),
            },
            ProtocolStep {
                function_name: "transport::CqReactor::poll_dispatch".to_string(),
                function_def_id: "transport::CqReactor::poll_dispatch".to_string(),
                actions: vec![
                    StepAction::AtomicOp {
                        place: "self.inner.might_block".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "store".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: None,
                        has_return: false,
                        return_label: None,
                        bb: 20,
                        span: "src/cq/queue_uring.rs:4530".to_string(),
                    },
                    StepAction::AtomicOp {
                        place: "self.inner.pending".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "load".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: None,
                        has_return: true,
                        return_label: Some("atomic_0_load".to_string()),
                        bb: 25,
                        span: "src/cq/queue_uring.rs:4535".to_string(),
                    },
                ],
                self_type: Some("transport::CqReactor".to_string()),
                span: "src/cq/queue_uring.rs:4524-4667".to_string(),
            },
        ];

        let shared_vars = vec![
            SharedVariable {
                place: "inner.pending".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec![
                    "transport::ChannelNotifier::notify".to_string(),
                    "transport::CqReactor::poll_dispatch".to_string(),
                ],
                methods_used: vec!["swap".to_string(), "load".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
            SharedVariable {
                place: "inner.might_block".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec![
                    "transport::ChannelNotifier::notify".to_string(),
                    "transport::CqReactor::poll_dispatch".to_string(),
                ],
                methods_used: vec!["load".to_string(), "store".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
        ];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "producer".to_string(),
            ActorConfig {
                functions: vec!["notify".to_string()],
                instances: "NUM_PRODUCERS".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );
        actor_map.insert(
            "reactor".to_string(),
            ActorConfig {
                functions: vec!["poll_dispatch".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "might_block".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "data_in_channel".to_string(),
            SharedVarConfig {
                tla_type: "0..MAX_DATA".to_string(),
                init: "0".to_string(),
            },
        );

        let mut side_effects = HashMap::new();
        side_effects.insert(
            "channel.send".to_string(),
            SideEffectConfig {
                var: "data_in_channel".to_string(),
                effect: "+1".to_string(),
            },
        );

        let mut constants = HashMap::new();
        constants.insert(
            "MAX_DATA".to_string(),
            "max items in channel (small for model checking: 2)".to_string(),
        );
        constants.insert(
            "NUM_PRODUCERS".to_string(),
            "number of producer processes (2)".to_string(),
        );

        let mut properties = HashMap::new();
        properties.insert(
            "NoLostWakeup".to_string(),
            "[](data_in_channel > 0 => <>(data_in_channel = 0))".to_string(),
        );

        let protocol = Protocol {
            name: "DekkerWakeup".to_string(),
            actors: vec!["producer".to_string(), "reactor".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects,
            properties,
            constants,
            composite_steps: vec![],
            reactor_model: None,
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);

        // Verify key structural elements are present.
        assert!(spec.contains("MODULE DekkerWakeup_Concurrent"));
        assert!(spec.contains("EXTENDS Naturals, FiniteSets"));
        assert!(spec.contains("CONSTANTS"));
        assert!(spec.contains("MAX_DATA"));
        assert!(spec.contains("NUM_PRODUCERS"));
        assert!(spec.contains("VARIABLES"));
        assert!(spec.contains("pending"));
        assert!(spec.contains("might_block"));
        assert!(spec.contains("producer_pc"));
        assert!(spec.contains("reactor_pc"));
        assert!(spec.contains("TypeOK =="));
        assert!(spec.contains("Init =="));
        assert!(spec.contains("Next =="));
        assert!(spec.contains("Fairness =="));
        assert!(spec.contains("Spec == Init /\\ [][Next]_vars /\\ Fairness"));
        assert!(spec.contains("NoLostWakeup"));
        assert!(spec.contains("WF_vars"));
        assert!(spec.contains("UNCHANGED"));
        assert!(spec.contains("===="));
        // Multi-instance producer should use function notation.
        assert!(spec.contains("Producers == 1..NUM_PRODUCERS"));
        assert!(spec.contains("[p \\in Producers |->"));

        // Bug 1: verify no invalid TLA+ identifiers (no parens, no dots).
        assert!(!spec.contains("(*"));
        assert!(!spec.contains("self_"));
        // Bug 3: ReactorStoreMightBlock should store TRUE (opposite of init FALSE).
        assert!(spec.contains("might_block' = TRUE"));
        // Bug 3: verify no FALSE store on might_block (the store IS TRUE).
        assert!(!spec.contains("might_block' = FALSE"));
    }

    #[test]
    fn test_sanitize_tla_name() {
        assert_eq!(sanitize_tla_name("(*_4).pending"), "pending");
        assert_eq!(sanitize_tla_name("(*(*(*_8).might_block))"), "might_block");
        assert_eq!(sanitize_tla_name("(*self).wakeup_flag"), "wakeup_flag");
        assert_eq!(sanitize_tla_name("inner.might_block"), "might_block");
        assert_eq!(sanitize_tla_name("self.inner.pending"), "pending");
        assert_eq!(sanitize_tla_name("saw_might_block))"), "saw_might_block");
        assert_eq!(sanitize_tla_name("(*_3)"), "v_3");
        assert_eq!(sanitize_tla_name("self_pending"), "pending");
        assert_eq!(sanitize_tla_name("counter"), "counter");
        // Bare digits must be prefixed to be valid TLA+ identifiers.
        assert_eq!(sanitize_tla_name("0"), "v_0");
        assert_eq!(sanitize_tla_name("1"), "v_1");
        // Empty after sanitization.
        assert_eq!(sanitize_tla_name(""), "v_unnamed");
        assert_eq!(sanitize_tla_name("(**)"), "v_unnamed");
    }

    #[test]
    fn test_branch_guard_generation() {
        // Boolean swap: value 0 = FALSE.
        let guard = build_branch_guard(
            "atomic_0_swap == 0",
            true,
            Some(&("was_pending".to_string(), "BOOLEAN".to_string())),
        );
        assert_eq!(guard, "was_pending = FALSE");

        // Boolean swap: false branch (negation).
        let guard = build_branch_guard(
            "atomic_0_swap == 0",
            false,
            Some(&("was_pending".to_string(), "BOOLEAN".to_string())),
        );
        assert_eq!(guard, "was_pending = TRUE");

        // Boolean load: value 1 = TRUE.
        let guard = build_branch_guard(
            "atomic_1_load == 1",
            true,
            Some(&("saw_might_block".to_string(), "BOOLEAN".to_string())),
        );
        assert_eq!(guard, "saw_might_block = TRUE");

        // No local info: fallback to comment.
        let guard = build_branch_guard("atomic_0_swap == 0", true, None);
        assert!(guard.starts_with("\\*"));
    }

    #[test]
    fn test_side_effect_var_inference() {
        let (ty, init) = infer_side_effect_type("+1");
        assert_eq!(ty, "Nat");
        assert_eq!(init, "0");

        let (ty, init) = infer_side_effect_type("TRUE");
        assert_eq!(ty, "BOOLEAN");
        assert_eq!(init, "FALSE");

        let (ty, init) = infer_side_effect_type("0");
        assert_eq!(ty, "Nat");
        assert_eq!(init, "0");
    }

    #[test]
    fn test_spec_with_branch_and_side_effects() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{ActorConfig, Protocol, SharedVarConfig, SideEffectConfig};

        // Build a protocol with branches and fd.write side effect.
        let steps = vec![
            ProtocolStep {
                function_name: "transport::ChannelNotifier::notify".to_string(),
                function_def_id: "transport::ChannelNotifier::notify".to_string(),
                actions: vec![
                    StepAction::SideEffect {
                        description: "channel.send".to_string(),
                        callee: "crossbeam_channel::Sender::send".to_string(),
                        bb: 0,
                        span: "src/cq/handler.rs:600".to_string(),
                    },
                    StepAction::AtomicOp {
                        place: "(*_4).pending".to_string(), // MIR-style place
                        atomic_type: "AtomicBool".to_string(),
                        method: "swap".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: None,
                        has_return: true,
                        return_label: Some("atomic_0_swap".to_string()),
                        bb: 5,
                        span: "src/cq/handler.rs:609".to_string(),
                    },
                    StepAction::AtomicOp {
                        place: "(*(*(*_8).might_block))".to_string(), // deeply nested MIR
                        atomic_type: "AtomicBool".to_string(),
                        method: "load".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: None,
                        has_return: true,
                        return_label: Some("atomic_1_load".to_string()),
                        bb: 10,
                        span: "src/cq/handler.rs:612".to_string(),
                    },
                    StepAction::Branch {
                        condition: "atomic_0_swap == 0".to_string(),
                        source_label: Some("atomic_0_swap".to_string()),
                        true_actions: vec![
                            StepAction::SideEffect {
                                description: "fd.write".to_string(),
                                callee: "libc::write".to_string(),
                                bb: 15,
                                span: "src/cq/handler.rs:618".to_string(),
                            },
                        ],
                        false_actions: vec![],
                        bb: 12,
                    },
                ],
                self_type: Some("transport::ChannelNotifier".to_string()),
                span: "src/cq/handler.rs:595-620".to_string(),
            },
        ];

        let shared_vars = vec![
            SharedVariable {
                place: "inner.pending".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec!["transport::ChannelNotifier::notify".to_string()],
                methods_used: vec!["swap".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
            SharedVariable {
                place: "inner.might_block".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec!["transport::ChannelNotifier::notify".to_string()],
                methods_used: vec!["load".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
            // Irrelevant var — should be filtered out (Bug 2).
            SharedVariable {
                place: "stats.bytes_received".to_string(),
                atomic_type: "AtomicU64".to_string(),
                accessed_by: vec!["transport::some_other_fn".to_string()],
                methods_used: vec!["fetch_add".to_string()],
                orderings_used: vec!["Relaxed".to_string()],
            },
        ];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "producer".to_string(),
            ActorConfig {
                functions: vec!["notify".to_string()],
                instances: "NUM_PRODUCERS".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "might_block".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "data_in_channel".to_string(),
            SharedVarConfig {
                tla_type: "0..MAX_DATA".to_string(),
                init: "0".to_string(),
            },
        );

        let mut side_effects = HashMap::new();
        side_effects.insert(
            "channel.send".to_string(),
            SideEffectConfig {
                var: "data_in_channel".to_string(),
                effect: "+1".to_string(),
            },
        );
        side_effects.insert(
            "fd.write".to_string(),
            SideEffectConfig {
                var: "woken".to_string(),
                effect: "TRUE".to_string(),
            },
        );

        let protocol = Protocol {
            name: "BranchTest".to_string(),
            actors: vec!["producer".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects,
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: vec![],
            reactor_model: None,
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);

        // Bug 1: no invalid TLA+ identifiers from MIR places in non-comment lines.
        // Comments (\* ...) may contain raw place descriptions, but VARIABLES,
        // Init, TypeOK, action bodies must not.
        for line in spec.lines() {
            let trimmed = line.trim();
            // Skip comment-only lines.
            if trimmed.starts_with("\\*") {
                continue;
            }
            assert!(
                !trimmed.contains("(*_"),
                "non-comment line must not contain MIR dereference: {trimmed}"
            );
        }
        assert!(spec.contains("pending"), "pending should appear");
        assert!(spec.contains("might_block"), "might_block should appear");

        // Bug 2: irrelevant bytes_received should not appear.
        assert!(!spec.contains("bytes_received"), "irrelevant var must be filtered");

        // Bug 4: woken (from fd.write side effect) should be declared.
        assert!(spec.contains("woken"), "woken side-effect var must be declared");
        assert!(spec.contains("woken' = TRUE"), "fd.write should set woken to TRUE");

        // Bug 5: branch guard should be a real expression, not a comment.
        // In multi-instance mode, the guard is parameterized: was_pending[p] = FALSE.
        assert!(
            spec.contains("was_pending[p] = FALSE") || spec.contains("was_pending = FALSE"),
            "true branch guard should check was_pending = FALSE (swap returned 0)"
        );
        assert!(
            spec.contains("was_pending[p] = TRUE") || spec.contains("was_pending = TRUE"),
            "false branch guard should check was_pending = TRUE"
        );

        // Structural: should have UNCHANGED including woken for non-modifying actions.
        assert!(spec.contains("UNCHANGED"));
    }

    #[test]
    fn test_dedup_matching_functions() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{ActorConfig, Protocol, SharedVarConfig};

        // Two steps that match the same "poll_dispatch" pattern (epoll + uring).
        let steps = vec![
            ProtocolStep {
                function_name: "transport::EpollReactor::poll_dispatch".to_string(),
                function_def_id: "transport::EpollReactor::poll_dispatch".to_string(),
                actions: vec![StepAction::AtomicOp {
                    place: "self.inner.pending".to_string(),
                    atomic_type: "AtomicBool".to_string(),
                    method: "load".to_string(),
                    ordering: "SeqCst".to_string(),
                    ordering2: None,
                    value: None,
                    has_return: true,
                    return_label: Some("atomic_0_load".to_string()),
                    bb: 0,
                    span: "queue_epoll.rs:100".to_string(),
                }],
                self_type: Some("transport::EpollReactor".to_string()),
                span: "queue_epoll.rs:90-200".to_string(),
            },
            ProtocolStep {
                function_name: "transport::UringReactor::poll_dispatch".to_string(),
                function_def_id: "transport::UringReactor::poll_dispatch".to_string(),
                actions: vec![StepAction::AtomicOp {
                    place: "self.inner.pending".to_string(),
                    atomic_type: "AtomicBool".to_string(),
                    method: "load".to_string(),
                    ordering: "SeqCst".to_string(),
                    ordering2: None,
                    value: None,
                    has_return: true,
                    return_label: Some("atomic_0_load".to_string()),
                    bb: 0,
                    span: "queue_uring.rs:100".to_string(),
                }],
                self_type: Some("transport::UringReactor".to_string()),
                span: "queue_uring.rs:90-200".to_string(),
            },
        ];

        let shared_vars = vec![SharedVariable {
            place: "inner.pending".to_string(),
            atomic_type: "AtomicBool".to_string(),
            accessed_by: vec![
                "transport::EpollReactor::poll_dispatch".to_string(),
                "transport::UringReactor::poll_dispatch".to_string(),
            ],
            methods_used: vec!["load".to_string()],
            orderings_used: vec!["SeqCst".to_string()],
        }];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "reactor".to_string(),
            ActorConfig {
                functions: vec!["poll_dispatch".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );

        let protocol = Protocol {
            name: "DedupTest".to_string(),
            actors: vec!["reactor".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects: HashMap::new(),
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: vec![],
            reactor_model: None,
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);

        // Bug 6: only one ReactorLoadPending action should exist (not two).
        let count = spec.matches("ReactorLoadPending").count();
        // Should appear exactly 3 times: action def, composite disjunct, fairness.
        assert_eq!(
            count, 3,
            "ReactorLoadPending should appear exactly 3 times (def + next + fairness), got {count}"
        );

        // Only one source should be listed (the first match).
        assert!(
            spec.contains("EpollReactor"),
            "first matching function should be included"
        );
        // The uring variant should be filtered out.
        assert!(
            !spec.contains("UringReactor"),
            "duplicate matching function should be filtered"
        );
    }

    #[test]
    fn test_composite_step_prepends_side_effect() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{
            ActorConfig, CompositeStep, Protocol, SharedVarConfig, SideEffectConfig,
        };

        // notify() only has atomics -- no channel.send() inside it.
        // The composite step should prepend channel.send before notify's actions.
        let steps = vec![ProtocolStep {
            function_name: "transport::ChannelNotifier::notify".to_string(),
            function_def_id: "transport::ChannelNotifier::notify".to_string(),
            actions: vec![
                StepAction::AtomicOp {
                    place: "self.inner.pending".to_string(),
                    atomic_type: "AtomicBool".to_string(),
                    method: "swap".to_string(),
                    ordering: "SeqCst".to_string(),
                    ordering2: None,
                    value: Some("true".to_string()),
                    has_return: true,
                    return_label: Some("atomic_0_swap".to_string()),
                    bb: 5,
                    span: "src/cq/handler.rs:609".to_string(),
                },
                StepAction::AtomicOp {
                    place: "self.inner.might_block".to_string(),
                    atomic_type: "AtomicBool".to_string(),
                    method: "load".to_string(),
                    ordering: "SeqCst".to_string(),
                    ordering2: None,
                    value: None,
                    has_return: true,
                    return_label: Some("atomic_1_load".to_string()),
                    bb: 10,
                    span: "src/cq/handler.rs:612".to_string(),
                },
            ],
            self_type: Some("transport::ChannelNotifier".to_string()),
            span: "src/cq/handler.rs:595-620".to_string(),
        }];

        let shared_vars = vec![
            SharedVariable {
                place: "inner.pending".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec!["transport::ChannelNotifier::notify".to_string()],
                methods_used: vec!["swap".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
            SharedVariable {
                place: "inner.might_block".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec!["transport::ChannelNotifier::notify".to_string()],
                methods_used: vec!["load".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
        ];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "producer".to_string(),
            ActorConfig {
                functions: vec!["ChannelNotifier::notify".to_string()],
                instances: "NUM_PRODUCERS".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "might_block".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "data_in_channel".to_string(),
            SharedVarConfig {
                tla_type: "0..MAX_DATA".to_string(),
                init: "0".to_string(),
            },
        );

        let mut side_effects = HashMap::new();
        side_effects.insert(
            "channel.send".to_string(),
            SideEffectConfig {
                var: "data_in_channel".to_string(),
                effect: "+1".to_string(),
            },
        );

        let mut constants = HashMap::new();
        constants.insert("MAX_DATA".to_string(), "2".to_string());
        constants.insert("NUM_PRODUCERS".to_string(), "2".to_string());

        let protocol = Protocol {
            name: "CompositeTest".to_string(),
            actors: vec!["producer".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects,
            properties: HashMap::new(),
            constants,
            composite_steps: vec![CompositeStep {
                actor: "producer".to_string(),
                name: "send_and_notify".to_string(),
                sequence: vec![
                    "channel.send".to_string(),
                    "ChannelNotifier::notify".to_string(),
                ],
            }],
            reactor_model: None,
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);

        // The composite step should create an action that increments data_in_channel.
        assert!(
            spec.contains("data_in_channel' = data_in_channel + 1"),
            "composite step should increment data_in_channel\n\nSpec:\n{spec}"
        );

        // The composite step's guard should check bounded channel.
        assert!(
            spec.contains("data_in_channel < MAX_DATA"),
            "composite step should guard against channel overflow\n\nSpec:\n{spec}"
        );

        // The composite step's first action should start from "idle" PC.
        assert!(
            spec.contains("producer_pc[p] = \"idle\""),
            "composite step should start from idle PC\n\nSpec:\n{spec}"
        );

        // The extracted function's first action should NOT start from "idle"
        // (it should start from the composite step's intermediate PC).
        assert!(
            spec.contains("send_and_notify_fn"),
            "function's first action should use composite intermediate PC\n\nSpec:\n{spec}"
        );

        // The spec should still contain the swap and load actions from notify().
        assert!(
            spec.contains("SwapPending"),
            "notify's swap action should be present\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("LoadMightBlock"),
            "notify's load action should be present\n\nSpec:\n{spec}"
        );
    }

    #[test]
    fn test_reactor_model_replaces_extracted_actions() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{
            ActorConfig, Protocol, ReactorAction, ReactorModel, SharedVarConfig,
        };

        // Reactor has extracted atomics that should be REPLACED by config actions.
        let steps = vec![
            ProtocolStep {
                function_name: "transport::ChannelNotifier::notify".to_string(),
                function_def_id: "transport::ChannelNotifier::notify".to_string(),
                actions: vec![StepAction::AtomicOp {
                    place: "self.inner.pending".to_string(),
                    atomic_type: "AtomicBool".to_string(),
                    method: "swap".to_string(),
                    ordering: "SeqCst".to_string(),
                    ordering2: None,
                    value: Some("true".to_string()),
                    has_return: true,
                    return_label: Some("atomic_0_swap".to_string()),
                    bb: 5,
                    span: "handler.rs:609".to_string(),
                }],
                self_type: Some("transport::ChannelNotifier".to_string()),
                span: "handler.rs:595-620".to_string(),
            },
            ProtocolStep {
                function_name: "transport::EpollCQ::poll_dispatch".to_string(),
                function_def_id: "transport::EpollCQ::poll_dispatch".to_string(),
                actions: vec![
                    StepAction::AtomicOp {
                        place: "self.might_block".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "store".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: Some("true".to_string()),
                        has_return: false,
                        return_label: None,
                        bb: 20,
                        span: "queue_epoll.rs:100".to_string(),
                    },
                    StepAction::AtomicOp {
                        place: "self.might_block".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "store".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: Some("false".to_string()),
                        has_return: false,
                        return_label: None,
                        bb: 25,
                        span: "queue_epoll.rs:110".to_string(),
                    },
                ],
                self_type: Some("transport::EpollCQ".to_string()),
                span: "queue_epoll.rs:90-200".to_string(),
            },
        ];

        let shared_vars = vec![
            SharedVariable {
                place: "inner.pending".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec![
                    "transport::ChannelNotifier::notify".to_string(),
                    "transport::EpollCQ::poll_dispatch".to_string(),
                ],
                methods_used: vec!["swap".to_string(), "load".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
            SharedVariable {
                place: "self.might_block".to_string(),
                atomic_type: "AtomicBool".to_string(),
                accessed_by: vec![
                    "transport::ChannelNotifier::notify".to_string(),
                    "transport::EpollCQ::poll_dispatch".to_string(),
                ],
                methods_used: vec!["store".to_string(), "load".to_string()],
                orderings_used: vec!["SeqCst".to_string()],
            },
        ];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "producer".to_string(),
            ActorConfig {
                functions: vec!["notify".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );
        actor_map.insert(
            "reactor".to_string(),
            ActorConfig {
                functions: vec!["poll_dispatch".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "might_block".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );

        let protocol = Protocol {
            name: "ReactorModelTest".to_string(),
            actors: vec!["producer".to_string(), "reactor".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects: HashMap::new(),
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: vec![],
            reactor_model: Some(ReactorModel {
                actor: "reactor".to_string(),
                actions: vec![
                    ReactorAction {
                        name: "set_might_block".to_string(),
                        pc_guard: "idle".to_string(),
                        condition: "".to_string(),
                        effects: vec!["might_block' = TRUE".to_string()],
                        next_pc: "check_pending".to_string(),
                    },
                    ReactorAction {
                        name: "abort_block".to_string(),
                        pc_guard: "check_pending".to_string(),
                        condition: "pending = TRUE".to_string(),
                        effects: vec![
                            "might_block' = FALSE".to_string(),
                            "pending' = FALSE".to_string(),
                        ],
                        next_pc: "idle".to_string(),
                    },
                    ReactorAction {
                        name: "enter_block".to_string(),
                        pc_guard: "check_pending".to_string(),
                        condition: "pending = FALSE".to_string(),
                        effects: vec![],
                        next_pc: "blocked".to_string(),
                    },
                ],
            }),
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);

        // Extracted reactor actions (StoreMightBlock) should NOT appear.
        assert!(
            !spec.contains("ReactorStoreMightBlock"),
            "extracted reactor actions should be replaced by reactor_model\n\nSpec:\n{spec}"
        );

        // Config-defined actions SHOULD appear.
        assert!(
            spec.contains("ReactorSetMightBlock"),
            "config action set_might_block should be present\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("ReactorAbortBlock"),
            "config action abort_block should be present\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("ReactorEnterBlock"),
            "config action enter_block should be present\n\nSpec:\n{spec}"
        );

        // PC states from reactor_model should appear.
        assert!(
            spec.contains("check_pending"),
            "reactor_model PC state should appear\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("blocked"),
            "reactor_model PC state should appear\n\nSpec:\n{spec}"
        );

        // Effects should appear in the spec body.
        assert!(
            spec.contains("might_block' = TRUE"),
            "set_might_block effect should appear\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("might_block' = FALSE"),
            "abort_block effect should appear\n\nSpec:\n{spec}"
        );

        // Branch guard from condition should appear.
        assert!(
            spec.contains("pending = TRUE"),
            "abort_block condition should appear as guard\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("pending = FALSE"),
            "enter_block condition should appear as guard\n\nSpec:\n{spec}"
        );

        // Producer actions should still be present (not affected by reactor_model).
        assert!(
            spec.contains("ProducerSwapPending"),
            "producer actions should not be affected\n\nSpec:\n{spec}"
        );
    }

    #[test]
    fn test_validate_reactor_model_warnings() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{
            ActorConfig, Protocol, ReactorAction, ReactorModel, SharedVarConfig,
        };

        // Reactor extracts store(true) and store(false) on might_block.
        let steps = vec![ProtocolStep {
            function_name: "transport::EpollCQ::poll_dispatch".to_string(),
            function_def_id: "transport::EpollCQ::poll_dispatch".to_string(),
            actions: vec![StepAction::AtomicOp {
                place: "self.might_block".to_string(),
                atomic_type: "AtomicBool".to_string(),
                method: "store".to_string(),
                ordering: "SeqCst".to_string(),
                ordering2: None,
                value: Some("true".to_string()),
                has_return: false,
                return_label: None,
                bb: 20,
                span: "queue_epoll.rs:100".to_string(),
            }],
            self_type: Some("transport::EpollCQ".to_string()),
            span: "queue_epoll.rs:90-200".to_string(),
        }];

        let shared_vars = vec![SharedVariable {
            place: "self.might_block".to_string(),
            atomic_type: "AtomicBool".to_string(),
            accessed_by: vec!["transport::EpollCQ::poll_dispatch".to_string()],
            methods_used: vec!["store".to_string()],
            orderings_used: vec!["SeqCst".to_string()],
        }];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "reactor".to_string(),
            ActorConfig {
                functions: vec!["poll_dispatch".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "might_block".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );
        shared_map.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );

        // Config action stores TRUE to might_block — matches extraction. Good.
        // Config action references pending in condition — pending is in shared config
        // but NOT in extracted atomics for reactor. Should warn.
        let protocol = Protocol {
            name: "ValidationTest".to_string(),
            actors: vec!["reactor".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects: HashMap::new(),
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: vec![],
            reactor_model: Some(ReactorModel {
                actor: "reactor".to_string(),
                actions: vec![
                    ReactorAction {
                        name: "set_might_block".to_string(),
                        pc_guard: "idle".to_string(),
                        condition: "".to_string(),
                        effects: vec!["might_block' = TRUE".to_string()],
                        next_pc: "check_pending".to_string(),
                    },
                    ReactorAction {
                        name: "abort_block".to_string(),
                        pc_guard: "check_pending".to_string(),
                        condition: "pending = TRUE".to_string(),
                        effects: vec![
                            "might_block' = FALSE".to_string(),
                            "pending' = FALSE".to_string(),
                        ],
                        next_pc: "idle".to_string(),
                    },
                ],
            }),
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);
        // Spec should still generate (validation is non-fatal).
        assert!(spec.contains("MODULE ValidationTest_Concurrent"));

        // Now test validation directly by creating an EmitContext.
        let mut ctx = EmitContext::new(&protocol, &steps, &shared_vars);
        ctx.analyze();
        let warnings = ctx.validate_reactor_model();

        // might_block' = TRUE matches extraction (store true exists). No warning.
        let has_might_block_true_warning = warnings.iter().any(|w|
            w.contains("set_might_block") && w.contains("might_block") && w.contains("TRUE"));
        assert!(
            !has_might_block_true_warning,
            "should NOT warn about might_block' = TRUE (matches extraction)\nWarnings: {warnings:?}"
        );

        // might_block' = FALSE does NOT match extraction (only store true exists). Should warn.
        let has_might_block_false_warning = warnings.iter().any(|w|
            w.contains("abort_block") && w.contains("might_block") && w.contains("FALSE"));
        assert!(
            has_might_block_false_warning,
            "should warn about might_block' = FALSE (no matching store)\nWarnings: {warnings:?}"
        );

        // pending is in shared config but NOT extracted for reactor. Should warn about condition ref.
        let has_pending_warning = warnings.iter().any(|w|
            w.contains("pending") && w.contains("condition"));
        assert!(
            has_pending_warning,
            "should warn about pending in condition (not in extracted atomics)\nWarnings: {warnings:?}"
        );
    }

    /// Pattern B inlined branches: when the InlinedCall already contains a load
    /// that captures a return value, `apply_inlined_branches` should synthesize
    /// a Branch action AFTER that load (rather than splicing in a standalone function).
    ///
    /// Scenario: `complete_raw` inlines `is_timed_out`. The InlinedCall contains
    /// a load with `has_return=true` and `return_label="saw_timed_out"`. After the
    /// InlinedCall, there's a store (the cancel action). The `inlined_branches`
    /// config tells us to branch on `saw_flag` gated by `check_flag`.
    ///
    /// Expected TLA+ chain:
    ///   idle → LoadFlag (captures saw_flag) → BranchTrue_check_flag (saw_flag=TRUE → idle)
    ///                                       → BranchFalse_check_flag (saw_flag=FALSE → StoreFlag → idle)
    #[test]
    fn test_inlined_branches_pattern_b() {
        use crate::analysis::concurrent_ops::{ProtocolStep, StepAction};
        use crate::analysis::shared_vars::SharedVariable;
        use crate::protocol_config::{ActorConfig, InlinedBranch, Protocol, SharedVarConfig};

        // Step 1: complete_raw has an InlinedCall to is_timed_out (containing a load)
        //         followed by a store.
        let steps = vec![
            ProtocolStep {
                function_name: "httpe::ResponseHandle::complete_raw".to_string(),
                function_def_id: "httpe::ResponseHandle::complete_raw".to_string(),
                actions: vec![
                    StepAction::InlinedCall {
                        callee_name: "httpe::ResponseHandle::is_timed_out".to_string(),
                        callee_actions: vec![StepAction::AtomicOp {
                            place: "self.flag".to_string(),
                            atomic_type: "AtomicBool".to_string(),
                            method: "load".to_string(),
                            ordering: "SeqCst".to_string(),
                            ordering2: None,
                            value: None,
                            has_return: true,
                            return_label: Some("saw_timed_out".to_string()),
                            bb: 3,
                            span: "response_handle.rs:80".to_string(),
                        }],
                        bb: 1,
                    },
                    StepAction::AtomicOp {
                        place: "self.flag".to_string(),
                        atomic_type: "AtomicBool".to_string(),
                        method: "store".to_string(),
                        ordering: "SeqCst".to_string(),
                        ordering2: None,
                        value: Some("true".to_string()),
                        has_return: false,
                        return_label: None,
                        bb: 10,
                        span: "response_handle.rs:95".to_string(),
                    },
                ],
                self_type: Some("httpe::ResponseHandle".to_string()),
                span: "response_handle.rs:70-100".to_string(),
            },
            // Step 2: standalone is_timed_out (1 action, idle→idle).
            ProtocolStep {
                function_name: "httpe::ResponseHandle::is_timed_out".to_string(),
                function_def_id: "httpe::ResponseHandle::is_timed_out".to_string(),
                actions: vec![StepAction::AtomicOp {
                    place: "self.flag".to_string(),
                    atomic_type: "AtomicBool".to_string(),
                    method: "load".to_string(),
                    ordering: "SeqCst".to_string(),
                    ordering2: None,
                    value: None,
                    has_return: true,
                    return_label: Some("saw_timed_out".to_string()),
                    bb: 0,
                    span: "response_handle.rs:80".to_string(),
                }],
                self_type: Some("httpe::ResponseHandle".to_string()),
                span: "response_handle.rs:75-85".to_string(),
            },
        ];

        let shared_vars = vec![SharedVariable {
            place: "self.flag".to_string(),
            atomic_type: "AtomicBool".to_string(),
            accessed_by: vec![
                "httpe::ResponseHandle::complete_raw".to_string(),
                "httpe::ResponseHandle::is_timed_out".to_string(),
            ],
            methods_used: vec!["load".to_string(), "store".to_string()],
            orderings_used: vec!["SeqCst".to_string()],
        }];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "handler".to_string(),
            ActorConfig {
                functions: vec!["complete_raw".to_string(), "is_timed_out".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared_map = HashMap::new();
        shared_map.insert(
            "flag".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );

        // inlined_branches config: is_timed_out's return value gates a branch.
        let mut inlined_branches = HashMap::new();
        inlined_branches.insert(
            "is_timed_out".to_string(),
            InlinedBranch {
                var: "saw_flag".to_string(),
                gates: "check_flag".to_string(),
            },
        );

        let protocol = Protocol {
            name: "InlinedBranchPatternB".to_string(),
            actors: vec!["handler".to_string()],
            actor: actor_map,
            shared: shared_map,
            side_effects: HashMap::new(),
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: vec![],
            reactor_model: None,
            inlined_branches,
            var_mapping: HashMap::new(),
        };

        let spec = generate_concurrent_spec(&steps, &shared_vars, &protocol);

        // The spec should contain the module.
        assert!(
            spec.contains("MODULE InlinedBranchPatternB_Concurrent"),
            "spec should have correct module name\n\nSpec:\n{spec}"
        );

        // The inlined load should produce a LoadFlag action that captures saw_flag.
        assert!(
            spec.contains("LoadFlag"),
            "inlined load should produce a LoadFlag action\n\nSpec:\n{spec}"
        );
        assert!(
            spec.contains("saw_flag"),
            "load return value should be captured as saw_flag local var\n\nSpec:\n{spec}"
        );

        // apply_inlined_branches should synthesize a branch after the load.
        // TRUE branch (saw_flag = TRUE): early return to idle (timed out, skip store).
        // FALSE branch (saw_flag = FALSE): proceed to store.
        assert!(
            spec.contains("BranchTrue") || spec.contains("check_flag"),
            "inlined_branches should synthesize a branch action after the load\n\nSpec:\n{spec}"
        );

        // The store should appear on the FALSE path (not timed out → do the cancel store).
        assert!(
            spec.contains("StoreFlag"),
            "the store action should be present (on the false/continue path)\n\nSpec:\n{spec}"
        );

        // The TRUE path should return to idle (early return when timed out).
        // Verify that a branch guard references saw_flag = TRUE or saw_flag = FALSE.
        let has_branch_guard = spec.contains("saw_flag = TRUE") || spec.contains("saw_flag = FALSE");
        assert!(
            has_branch_guard,
            "branch guard should reference saw_flag with a boolean check\n\nSpec:\n{spec}"
        );

        // Verify proper structure: VARIABLES, Init, Next, Spec.
        assert!(spec.contains("VARIABLES"), "spec must have VARIABLES\n\nSpec:\n{spec}");
        assert!(spec.contains("Init =="), "spec must have Init\n\nSpec:\n{spec}");
        assert!(spec.contains("Next =="), "spec must have Next\n\nSpec:\n{spec}");
        assert!(spec.contains("===="), "spec must have module terminator\n\nSpec:\n{spec}");
    }
}
