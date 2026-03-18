//! Generate composed TLA+ specifications from ActorModel data.
//!
//! Unlike `emit_concurrent_tla.rs` which generates per-protocol specs from
//! individual `ProtocolStep`s, this emitter takes the call-graph-extracted
//! `ActorModel`s and `ChannelModel`s and produces a single unified TLA+ spec
//! with ALL actors, ALL channels, and ALL shared state in one model.
//!
//! The generated spec follows the same structural conventions as the
//! hand-crafted `RequestLifecycle_Composed.tla`:
//! - CONSTANTS section with actor instance counts and channel capacities
//! - VARIABLES section with channels as sequences, per-actor PCs, shared atomics
//! - Per-actor actions derived from ActorAction loop bodies
//! - Channel send/recv as Append/Head+Tail operations
//! - Blocking syscall modeled as might_block/pending Dekker pattern
//! - Fairness: WF for non-blocking, SF for blocking recv/syscall
//! - Properties from protocol config

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::fmt::Write;

use crate::analysis::channels::ChannelModel;
use crate::analysis::concurrent_ops::{ActorAction, ActorModel, DispatchArm, StepAction};
use crate::analysis::shared_vars::SharedVariable;
use crate::protocol_config::Protocol;

// ---------------------------------------------------------------------------
// Public entry point
// ---------------------------------------------------------------------------

/// Generate a composed TLA+ specification from actor models and channels.
///
/// `actor_models` are the call-graph-extracted actor loop bodies.
/// `channels` are the identified cross-actor channels.
/// `shared_vars` are the shared atomic variables.
/// `protocol` is the user-supplied protocol configuration.
pub fn generate_composed_spec(
    actor_models: &[ActorModel],
    channels: &[ChannelModel],
    shared_vars: &[SharedVariable],
    protocol: &Protocol,
) -> String {
    let mut ctx = ComposedEmitContext::new(protocol, actor_models, channels, shared_vars);
    ctx.analyze();
    ctx.emit()
}

// ---------------------------------------------------------------------------
// Internal types
// ---------------------------------------------------------------------------

/// Flattened action ready for TLA+ emission.
#[derive(Debug, Clone)]
struct FlatAction {
    /// TLA+ action name, e.g. "ReactorChannelRecv"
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
    /// Source comment
    comment: String,
    /// Optional guard condition (TLA+ expression)
    guard: Option<String>,
    /// Fairness kind: "WF" for normal, "SF" for blocking, "none" for non-deterministic
    fairness: FairnessKind,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum FairnessKind {
    /// Weak fairness (WF): if continuously enabled, eventually taken
    Weak,
    /// Strong fairness (SF): if repeatedly enabled, eventually taken
    Strong,
    /// No fairness: non-deterministic (external events, failures)
    None,
}

/// Per-actor local variable.
#[derive(Debug, Clone)]
struct LocalVar {
    name: String,
    tla_type: String,
    init: String,
    actor: String,
}

/// Collected context for building the composed TLA+ spec.
struct ComposedEmitContext<'a> {
    protocol: &'a Protocol,
    actor_models: &'a [ActorModel],
    channels: &'a [ChannelModel],
    shared_vars: &'a [SharedVariable],

    // Derived during analyze():
    /// Map from normalized place to TLA+ variable name
    shared_var_names: BTreeMap<String, String>,
    /// Shared variable TLA+ types
    shared_var_types: BTreeMap<String, String>,
    /// Shared variable initial values
    shared_var_inits: BTreeMap<String, String>,
    /// Channel TLA+ variable names
    channel_vars: BTreeMap<String, ChannelInfo>,
    /// All flattened actions
    actions: Vec<FlatAction>,
    /// Per-actor PC state sets
    actor_pc_states: BTreeMap<String, BTreeSet<String>>,
    /// Multi-instance actors (instances != "1")
    multi_instance_actors: BTreeMap<String, String>,
    /// Per-actor local variables
    local_vars: Vec<LocalVar>,
    /// Map from atomic return_label to (local_var_name, tla_type)
    label_to_local: BTreeMap<String, (String, String)>,
    /// Set of used action names for O(1) disambiguation
    used_action_names: HashSet<String>,
    /// Counter per action base name for suffix generation
    action_name_counts: HashMap<String, usize>,
}

#[derive(Debug, Clone)]
struct ChannelInfo {
    /// TLA+ variable name for this channel (e.g. "work_queue")
    var_name: String,
    /// Item type description
    item_type: String,
    /// Capacity (None = unbounded, modeled as some large constant)
    capacity: Option<u32>,
    /// Constant name for capacity (e.g. "WORK_QUEUE_CAP")
    capacity_const: String,
}

impl<'a> ComposedEmitContext<'a> {
    fn new(
        protocol: &'a Protocol,
        actor_models: &'a [ActorModel],
        channels: &'a [ChannelModel],
        shared_vars: &'a [SharedVariable],
    ) -> Self {
        Self {
            protocol,
            actor_models,
            channels,
            shared_vars,
            shared_var_names: BTreeMap::new(),
            shared_var_types: BTreeMap::new(),
            shared_var_inits: BTreeMap::new(),
            channel_vars: BTreeMap::new(),
            actions: Vec::new(),
            actor_pc_states: BTreeMap::new(),
            multi_instance_actors: BTreeMap::new(),
            local_vars: Vec::new(),
            label_to_local: BTreeMap::new(),
            used_action_names: HashSet::new(),
            action_name_counts: HashMap::new(),
        }
    }

    // -------------------------------------------------------------------
    // Analysis pass
    // -------------------------------------------------------------------

    fn analyze(&mut self) {
        // 1. Build shared variable maps from extraction + protocol config.
        self.build_shared_vars();

        // 2. Build channel variable maps.
        self.build_channel_vars();

        // 3. Identify multi-instance actors from protocol config.
        for (actor_name, actor_config) in &self.protocol.actor {
            if actor_config.instances != "1" {
                self.multi_instance_actors
                    .insert(actor_name.clone(), actor_config.instances.clone());
            }
        }

        // 4. Deep-prune actor models: remove AtomicStep actions whose operations
        //    don't touch any protocol-relevant shared variable. This eliminates
        //    operational atomics (counters, stats) that inflate the TLA+ spec.
        let pruned_models = self.prune_irrelevant_atomic_steps();

        // 5. Flatten each ActorModel's loop_body into FlatActions.
        for actor_model in &pruned_models {
            let actor = &actor_model.name;
            self.actor_pc_states
                .entry(actor.clone())
                .or_default()
                .insert("idle".to_string());

            let mut step_idx = 0usize;
            self.flatten_actor_actions(
                &actor_model.loop_body,
                actor,
                &mut step_idx,
                "idle",
                "idle",
            );
        }

        // 6. Remove pure no-op actions (empty updates, no guard, no modified vars)
        //    that exist only as PC transitions. These arise from empty Dispatch
        //    arms (tracing, logging) after AtomicStep pruning.
        self.remove_noop_actions();

        // 7. Abstraction 3: Merge consecutive atomic actions from the same
        //    function that form a linear PC chain (no branching between them)
        //    into a single TLA+ action with combined updates.
        self.merge_consecutive_atomic_actions();

        // 8. Prune dead variables: remove shared/local variables that no action
        //    reads, writes, or references in guards/properties.
        self.prune_dead_variables();
    }

    /// Remove no-op FlatActions: those with no updates, no guard, and no
    /// modified variables. These are pure PC transitions that arise from
    /// empty Dispatch/Conditional arms (e.g., tracing log-level switches).
    ///
    /// When a no-op action at PC=A transitions to PC=B, we rewrite all other
    /// actions that reference PC=B to instead reference PC=A (shortcutting
    /// past the no-op). Then remove the no-op.
    fn remove_noop_actions(&mut self) {
        // Iteratively remove no-ops until no more can be removed.
        let mut total_removed = 0usize;
        loop {
            let mut noop_indices: Vec<usize> = Vec::new();

            for (i, action) in self.actions.iter().enumerate() {
                if action.updates.is_empty()
                    && action.guard.is_none()
                    && action.modified_vars.is_empty()
                {
                    // This is a pure no-op PC transition.
                    noop_indices.push(i);
                }
            }

            if noop_indices.is_empty() {
                break;
            }

            // Build a PC rewrite map: for each no-op, map its pc_next to pc_guard
            // (shortcut past the no-op). But only if the no-op's pc_guard is the
            // ONLY action guarded by that PC (otherwise multiple actions share the
            // PC and we can't shortcut).
            let mut pc_rewrite: BTreeMap<String, String> = BTreeMap::new();

            for &i in &noop_indices {
                let action = &self.actions[i];
                // The no-op transitions from pc_guard to pc_next.
                // Other actions guarded by pc_next should be rewritten to pc_guard.
                // But only if this is the only way to reach pc_next.
                let next_pc = &action.pc_next;
                let guard_pc = &action.pc_guard;

                // Don't rewrite if guard == next (self-loop).
                if guard_pc == next_pc {
                    continue;
                }

                // Don't rewrite "idle" -- it's the loop boundary.
                if next_pc == "idle" || guard_pc == "idle" {
                    continue;
                }

                pc_rewrite.insert(next_pc.clone(), guard_pc.clone());
            }

            if pc_rewrite.is_empty() {
                break;
            }

            // Apply PC rewrites to all actions.
            for action in &mut self.actions {
                if let Some(new_guard) = pc_rewrite.get(&action.pc_guard) {
                    action.pc_guard = new_guard.clone();
                }
                if let Some(new_next) = pc_rewrite.get(&action.pc_next) {
                    action.pc_next = new_next.clone();
                }
            }

            // Remove the no-op actions (they now have guard == next after rewrite,
            // or we can just remove them since their transitions are bypassed).
            let remove_set: BTreeSet<usize> = noop_indices.into_iter().collect();
            let before = self.actions.len();
            let mut new_actions: Vec<FlatAction> = Vec::with_capacity(self.actions.len());
            for (i, action) in self.actions.drain(..).enumerate() {
                if remove_set.contains(&i) && action.pc_guard != "idle" {
                    continue; // Remove this no-op.
                }
                new_actions.push(action);
            }
            self.actions = new_actions;
            let removed = before - self.actions.len();
            total_removed += removed;

            if removed == 0 {
                break; // No progress, stop.
            }
        }

        // Clean up PC states.
        if total_removed > 0 {
            let mut used_pcs: BTreeSet<String> = BTreeSet::new();
            for action in &self.actions {
                used_pcs.insert(action.pc_guard.clone());
                used_pcs.insert(action.pc_next.clone());
            }
            for (_actor, pc_states) in &mut self.actor_pc_states {
                pc_states.retain(|pc| used_pcs.contains(pc));
            }

            eprintln!(
                "chronicle-composed: removed {} no-op PC transitions",
                total_removed,
            );
        }
    }

    /// Abstraction 3: Action Grouping.
    ///
    /// When multiple atomic operations appear in a linear chain (A's pc_next
    /// == B's pc_guard, and no other action shares that pc_guard or pc_next),
    /// they execute without interleaving from the perspective of other actors.
    /// Merge them into a single FlatAction.
    ///
    /// This collapses chains like:
    ///   LoadPending(pc=idle, next=reactor_1) + SwapPending(pc=reactor_1, next=reactor_2)
    /// into:
    ///   LoadAndSwapPending(pc=idle, next=reactor_2, updates=[both])
    fn merge_consecutive_atomic_actions(&mut self) {
        if self.actions.is_empty() {
            return;
        }

        // Build a map: pc_value -> indices of actions guarded by that PC.
        let mut pc_guard_map: BTreeMap<String, Vec<usize>> = BTreeMap::new();
        let mut pc_next_map: BTreeMap<String, Vec<usize>> = BTreeMap::new();
        for (i, action) in self.actions.iter().enumerate() {
            pc_guard_map
                .entry(action.pc_guard.clone())
                .or_default()
                .push(i);
            pc_next_map
                .entry(action.pc_next.clone())
                .or_default()
                .push(i);
        }

        // Find mergeable chains: action A at index i, action B at index j where:
        //   A.pc_next == B.pc_guard
        //   A.pc_next is used by EXACTLY one action as pc_guard (no branching)
        //   A.pc_next is used by EXACTLY one action as pc_next (not a join point)
        //   A and B belong to the same actor
        //   Neither has a guard condition (would need conjunction logic)
        //   The intermediate PC is not "idle" (don't merge across loop boundaries)
        let mut merge_into: BTreeMap<usize, usize> = BTreeMap::new(); // target -> source (B merges into A)

        for (i, action_a) in self.actions.iter().enumerate() {
            let intermediate_pc = &action_a.pc_next;

            // Skip if this is a loop boundary or already merged.
            if intermediate_pc == "idle" || merge_into.contains_key(&i) {
                continue;
            }

            // Check: exactly one action guarded by this PC.
            let guarded = pc_guard_map.get(intermediate_pc);
            if guarded.map_or(true, |v| v.len() != 1) {
                continue;
            }
            let j = guarded.unwrap()[0];

            // Check: exactly one action targeting this PC as next.
            let targeting = pc_next_map.get(intermediate_pc);
            if targeting.map_or(true, |v| v.len() != 1) {
                continue;
            }

            // Check: same actor.
            let action_b = &self.actions[j];
            if action_a.actor != action_b.actor {
                continue;
            }

            // Check: neither has a guard.
            if action_a.guard.is_some() || action_b.guard.is_some() {
                continue;
            }

            // Check: B is not already a merge source.
            if merge_into.values().any(|&src| src == j) {
                continue;
            }

            merge_into.insert(j, i);
        }

        if merge_into.is_empty() {
            return;
        }

        let merge_count = merge_into.len();

        // Apply merges: fold B's updates into A, update A's pc_next to B's pc_next.
        // Process in reverse order to handle chains (A <- B <- C).
        let mut merged_indices: BTreeSet<usize> = BTreeSet::new();

        // Build chains: follow merge_into to find the root of each chain.
        let mut chain_roots: BTreeMap<usize, Vec<usize>> = BTreeMap::new();
        for (&target, &source) in &merge_into {
            // Find root of chain: follow source backwards.
            let mut root = source;
            while let Some(&prev) = merge_into.get(&root) {
                // `root` is also a target; its source is `prev`.
                // Wait, merge_into maps target -> source. If `root` appears as a target,
                // then root should merge into prev.
                // Actually we want: root is the earliest action in the chain.
                // merge_into[target] = source means "target merges into source."
                // So if source is itself a target of another merge, follow it.
                root = prev;
            }
            chain_roots.entry(root).or_default().push(target);
        }

        // Sort each chain's targets by their pc_guard order.
        for (_root, targets) in &mut chain_roots {
            targets.sort();
        }

        // Now apply: for each chain root, absorb all targets in order.
        for (root, targets) in &chain_roots {
            for &target in targets {
                let target_action = self.actions[target].clone();
                let root_action = &mut self.actions[*root];

                // Combine updates.
                root_action.updates.extend(target_action.updates);
                root_action
                    .modified_vars
                    .extend(target_action.modified_vars);

                // Update name to indicate merged action.
                root_action.name = format!("{}_{}", root_action.name, short_action_suffix(&target_action.name));

                // Update comment.
                root_action.comment = format!(
                    "{} + {}",
                    root_action.comment, target_action.comment
                );

                // Update pc_next to the target's next.
                root_action.pc_next = target_action.pc_next;

                merged_indices.insert(target);
            }
        }

        // Remove merged actions (they've been folded into their roots).
        let mut new_actions: Vec<FlatAction> = Vec::with_capacity(self.actions.len() - merged_indices.len());
        for (i, action) in self.actions.drain(..).enumerate() {
            if !merged_indices.contains(&i) {
                new_actions.push(action);
            }
        }
        self.actions = new_actions;

        // Remove intermediate PC states that are no longer referenced.
        let mut used_pcs: BTreeSet<String> = BTreeSet::new();
        for action in &self.actions {
            used_pcs.insert(action.pc_guard.clone());
            used_pcs.insert(action.pc_next.clone());
        }
        for (_actor, pc_states) in &mut self.actor_pc_states {
            pc_states.retain(|pc| used_pcs.contains(pc));
        }

        eprintln!(
            "chronicle-composed: merged {} consecutive atomic actions into {} chains",
            merge_count,
            chain_roots.len(),
        );
    }

    /// Deep-prune actor models: remove AtomicStep actions whose atomic
    /// operations don't touch any protocol-relevant shared variable.
    ///
    /// A shared variable is "protocol-relevant" if it appears in either:
    ///   - protocol.shared (explicitly defined variables like pending, might_block)
    ///   - protocol.var_mapping (mapped from MIR places to logical names)
    ///
    /// An AtomicStep is relevant if ANY of its atomic ops' `place` field
    /// resolves to a protocol-relevant variable.
    ///
    /// Returns cloned actor models with irrelevant AtomicSteps removed.
    fn prune_irrelevant_atomic_steps(&self) -> Vec<ActorModel> {
        // Build the set of protocol-relevant variable names.
        let mut relevant_vars: BTreeSet<String> = BTreeSet::new();
        for name in self.protocol.shared.keys() {
            relevant_vars.insert(name.clone());
        }
        // Also include targets of var_mapping.
        for target in self.protocol.var_mapping.values() {
            relevant_vars.insert(target.clone());
        }
        // Also include sources of var_mapping (raw MIR place names).
        for source in self.protocol.var_mapping.keys() {
            relevant_vars.insert(source.clone());
        }

        if relevant_vars.is_empty() {
            // No protocol-defined shared vars -- can't prune, return as-is.
            return self.actor_models.to_vec();
        }

        let mut pruned_count = 0usize;
        let mut kept_count = 0usize;

        let pruned_models: Vec<ActorModel> = self.actor_models.iter().map(|am| {
            let pruned_body = prune_actor_actions(&am.loop_body, &relevant_vars, &self.protocol.var_mapping, &mut pruned_count, &mut kept_count);
            ActorModel {
                name: am.name.clone(),
                entry_fn: am.entry_fn.clone(),
                is_loop: am.is_loop,
                loop_body: pruned_body,
                reachable_fns: am.reachable_fns.clone(),
            }
        }).collect();

        if pruned_count > 0 {
            eprintln!(
                "chronicle-composed: deep-pruned {} irrelevant AtomicSteps (kept {})",
                pruned_count, kept_count,
            );
        }

        pruned_models
    }

    /// Remove shared and local variables that are never referenced by any action
    /// or protocol property. This dramatically reduces the state space when only
    /// a handful of the extracted variables appear in the actor model.
    fn prune_dead_variables(&mut self) {
        // Collect all variable names that appear in any action's modified_vars,
        // updates, or guard conditions.
        let mut alive: BTreeSet<String> = BTreeSet::new();

        for action in &self.actions {
            // Variables explicitly modified.
            for var in &action.modified_vars {
                alive.insert(var.clone());
            }
            // Scan update text for variable name references (both reads and writes).
            for update in &action.updates {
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
            // Scan guard conditions.
            if let Some(ref guard) = action.guard {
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

        // Also keep variables referenced in protocol properties.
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
            self.shared_var_types.remove(name);
            self.shared_var_inits.remove(name);
            self.shared_var_names.retain(|_, v| v != name);
        }

        // Prune local vars.
        let dead_locals: Vec<String> = self
            .local_vars
            .iter()
            .filter(|lv| !alive.contains(&lv.name))
            .map(|lv| lv.name.clone())
            .collect();
        self.local_vars.retain(|lv| !dead_locals.contains(&lv.name));

        let total_pruned = dead_shared.len() + dead_locals.len();
        if total_pruned > 0 {
            eprintln!(
                "chronicle-composed: pruned {} dead variables ({} shared, {} local)",
                total_pruned,
                dead_shared.len(),
                dead_locals.len()
            );
        }
    }

    fn build_shared_vars(&mut self) {
        // Collect from extraction.
        for sv in self.shared_vars {
            let tla_name = sanitize_tla_name(&sv.place);

            // Apply var_mapping if configured.
            let tla_name = self
                .protocol
                .var_mapping
                .get(&tla_name)
                .cloned()
                .unwrap_or(tla_name);

            let tla_type = atomic_type_to_tla(&sv.atomic_type);
            if !self.shared_var_types.contains_key(&tla_name) {
                self.shared_var_types
                    .insert(tla_name.clone(), tla_type.clone());
                self.shared_var_inits
                    .insert(tla_name.clone(), default_init_for_type(&tla_type));
            }
            self.shared_var_names
                .insert(sv.place.clone(), tla_name.clone());
        }

        // Override from protocol config.
        for (config_name, config) in &self.protocol.shared {
            self.shared_var_types
                .insert(config_name.clone(), config.tla_type.clone());
            self.shared_var_inits
                .insert(config_name.clone(), config.init.clone());
        }
    }

    fn build_channel_vars(&mut self) {
        for ch in self.channels {
            let var_name = sanitize_channel_name(&ch.name);
            let capacity_const = format!("{}_CAP", var_name.to_uppercase());
            self.channel_vars.insert(
                ch.name.clone(),
                ChannelInfo {
                    var_name,
                    item_type: ch.item_type.clone(),
                    capacity: ch.capacity,
                    capacity_const,
                },
            );
        }
    }

    // -------------------------------------------------------------------
    // Flatten ActorActions into FlatActions
    // -------------------------------------------------------------------

    fn flatten_actor_actions(
        &mut self,
        actions: &[ActorAction],
        actor: &str,
        step_idx: &mut usize,
        entry_pc: &str,
        exit_pc: &str,
    ) {
        let mut current_pc = entry_pc.to_string();

        for (i, action) in actions.iter().enumerate() {
            let is_last = i == actions.len() - 1;
            let next_exit = if is_last {
                exit_pc.to_string()
            } else {
                *step_idx += 1;
                let pc = format!("{}_{}", actor, step_idx);
                self.actor_pc_states
                    .entry(actor.to_string())
                    .or_default()
                    .insert(pc.clone());
                pc
            };

            match action {
                ActorAction::AtomicStep {
                    function_name,
                    actions: step_actions,
                    span,
                } => {
                    let fn_short = short_function_name(function_name);
                    self.flatten_step_actions(
                        step_actions,
                        actor,
                        &fn_short,
                        span,
                        step_idx,
                        &current_pc,
                        &next_exit,
                    );
                    current_pc = next_exit;
                }

                ActorAction::ChannelSend {
                    channel_type, span, ..
                } => {
                    *step_idx += 1;
                    let action_name = self.disambiguate_action_name(&format!(
                        "{}Send{}",
                        capitalize(actor),
                        capitalize_snake(channel_type)
                    ));

                    let (var_name, cap_const) =
                        self.resolve_channel(channel_type);

                    let mut updates = Vec::new();
                    let mut modified = BTreeSet::new();

                    // Guard: channel not full
                    let guard = Some(format!("Len({var_name}) < {cap_const}"));

                    // Effect: append an opaque item (modeled as step_idx)
                    updates.push(format!(
                        "{var_name}' = Append({var_name}, {step_idx})"
                    ));
                    modified.insert(var_name.clone());

                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_exit.clone(),
                        actor: actor.to_string(),
                        updates,
                        modified_vars: modified,
                        comment: format!("channel send: {channel_type}  [{span}]"),
                        guard,
                        fairness: FairnessKind::Weak,
                    });

                    current_pc = next_exit;
                }

                ActorAction::ChannelRecv {
                    channel_type,
                    blocking,
                    span,
                    ..
                } => {
                    *step_idx += 1;
                    let action_name = self.disambiguate_action_name(&format!(
                        "{}Recv{}",
                        capitalize(actor),
                        capitalize_snake(channel_type)
                    ));

                    let (var_name, _cap_const) =
                        self.resolve_channel(channel_type);

                    let local_var = self.ensure_local_var(
                        actor,
                        &format!("recv_{}", sanitize_tla_name(channel_type)),
                        "Nat",
                    );

                    let mut updates = Vec::new();
                    let mut modified = BTreeSet::new();

                    // Guard: channel not empty
                    let guard = Some(format!("Len({var_name}) > 0"));

                    // Effect: dequeue head
                    updates.push(format!("{local_var}' = Head({var_name})"));
                    updates.push(format!("{var_name}' = Tail({var_name})"));
                    modified.insert(local_var);
                    modified.insert(var_name.clone());

                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    let fairness = if *blocking {
                        FairnessKind::Strong
                    } else {
                        FairnessKind::Weak
                    };

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_exit.clone(),
                        actor: actor.to_string(),
                        updates,
                        modified_vars: modified,
                        comment: format!(
                            "channel recv{}: {channel_type}  [{span}]",
                            if *blocking { " (blocking)" } else { "" }
                        ),
                        guard,
                        fairness,
                    });

                    current_pc = next_exit;
                }

                ActorAction::BlockingSyscall { syscall, span, .. } => {
                    *step_idx += 1;

                    // Model as two actions: enter-block and wakeup.
                    let block_name = self.disambiguate_action_name(&format!(
                        "{}Block{}",
                        capitalize(actor),
                        capitalize_snake(syscall)
                    ));

                    let block_pc = format!("{}_blocked_{}", actor, step_idx);
                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(block_pc.clone());
                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    // Enter block: set might_block if it exists as shared var.
                    let has_might_block = self.shared_var_types.contains_key("might_block");
                    let mut block_updates = Vec::new();
                    let mut block_modified = BTreeSet::new();
                    if has_might_block {
                        block_updates.push("might_block' = TRUE".to_string());
                        block_modified.insert("might_block".to_string());
                    }

                    self.actions.push(FlatAction {
                        name: block_name,
                        pc_guard: current_pc.clone(),
                        pc_next: block_pc.clone(),
                        actor: actor.to_string(),
                        updates: block_updates,
                        modified_vars: block_modified,
                        comment: format!("enter blocking syscall: {syscall}  [{span}]"),
                        guard: None,
                        fairness: FairnessKind::Weak,
                    });

                    // Wakeup action
                    let wakeup_name = self.disambiguate_action_name(&format!(
                        "{}Wakeup{}",
                        capitalize(actor),
                        capitalize_snake(syscall)
                    ));

                    let mut wakeup_updates = Vec::new();
                    let mut wakeup_modified = BTreeSet::new();
                    if has_might_block {
                        wakeup_updates.push("might_block' = FALSE".to_string());
                        wakeup_modified.insert("might_block".to_string());
                    }

                    self.actions.push(FlatAction {
                        name: wakeup_name,
                        pc_guard: block_pc,
                        pc_next: next_exit.clone(),
                        actor: actor.to_string(),
                        updates: wakeup_updates,
                        modified_vars: wakeup_modified,
                        comment: format!("wakeup from: {syscall}  [{span}]"),
                        guard: None,
                        fairness: FairnessKind::Strong,
                    });

                    current_pc = next_exit;
                }

                ActorAction::Dispatch {
                    discriminant,
                    arms,
                    span,
                    ..
                } => {
                    self.flatten_dispatch(
                        actor,
                        discriminant,
                        arms,
                        span,
                        step_idx,
                        &current_pc,
                        &next_exit,
                    );
                    current_pc = next_exit;
                }

                ActorAction::Conditional {
                    condition,
                    then_actions,
                    else_actions,
                    span,
                    ..
                } => {
                    self.flatten_conditional(
                        actor,
                        condition,
                        then_actions,
                        else_actions,
                        span,
                        step_idx,
                        &current_pc,
                        &next_exit,
                    );
                    current_pc = next_exit;
                }

                ActorAction::PlainCall {
                    function_name,
                    span,
                    ..
                } => {
                    // Plain calls without atomics are modeled as no-op PC transitions.
                    *step_idx += 1;
                    let action_name = self.disambiguate_action_name(&format!(
                        "{}Call{}",
                        capitalize(actor),
                        capitalize_snake(&short_function_name(function_name))
                    ));

                    self.actor_pc_states
                        .entry(actor.to_string())
                        .or_default()
                        .insert(current_pc.clone());

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_exit.clone(),
                        actor: actor.to_string(),
                        updates: Vec::new(),
                        modified_vars: BTreeSet::new(),
                        comment: format!(
                            "plain call: {}  [{span}]",
                            short_function_name(function_name)
                        ),
                        guard: None,
                        fairness: FairnessKind::Weak,
                    });

                    current_pc = next_exit;
                }
            }
        }
    }

    /// Flatten a Dispatch (match) into per-arm actions.
    fn flatten_dispatch(
        &mut self,
        actor: &str,
        discriminant: &str,
        arms: &[DispatchArm],
        _span: &str,
        step_idx: &mut usize,
        entry_pc: &str,
        exit_pc: &str,
    ) {
        self.actor_pc_states
            .entry(actor.to_string())
            .or_default()
            .insert(entry_pc.to_string());

        for arm in arms {
            let arm_label = sanitize_tla_name(&arm.label);
            *step_idx += 1;

            if arm.actions.is_empty() {
                // Empty arm: just a guarded PC transition to exit.
                let action_name = self.disambiguate_action_name(&format!(
                    "{}Dispatch{}",
                    capitalize(actor),
                    capitalize_snake(&arm_label)
                ));

                self.actions.push(FlatAction {
                    name: action_name,
                    pc_guard: entry_pc.to_string(),
                    pc_next: exit_pc.to_string(),
                    actor: actor.to_string(),
                    updates: Vec::new(),
                    modified_vars: BTreeSet::new(),
                    comment: format!("dispatch {discriminant}: {}", arm.label),
                    guard: None,
                    fairness: FairnessKind::Weak,
                });
            } else {
                // Arm with actions: create arm-entry PC, flatten actions, converge to exit_pc.
                let arm_entry_pc = format!("{}_{}_arm_{}", actor, step_idx, arm_label);
                self.actor_pc_states
                    .entry(actor.to_string())
                    .or_default()
                    .insert(arm_entry_pc.clone());

                let action_name = self.disambiguate_action_name(&format!(
                    "{}Dispatch{}",
                    capitalize(actor),
                    capitalize_snake(&arm_label)
                ));

                self.actions.push(FlatAction {
                    name: action_name,
                    pc_guard: entry_pc.to_string(),
                    pc_next: arm_entry_pc.clone(),
                    actor: actor.to_string(),
                    updates: Vec::new(),
                    modified_vars: BTreeSet::new(),
                    comment: format!("dispatch {discriminant}: {}", arm.label),
                    guard: None,
                    fairness: FairnessKind::Weak,
                });

                self.flatten_actor_actions(
                    &arm.actions,
                    actor,
                    step_idx,
                    &arm_entry_pc,
                    exit_pc,
                );
            }
        }
    }

    /// Flatten a Conditional (if-else) into true/false branch actions.
    fn flatten_conditional(
        &mut self,
        actor: &str,
        condition: &str,
        then_actions: &[ActorAction],
        else_actions: &[ActorAction],
        _span: &str,
        step_idx: &mut usize,
        entry_pc: &str,
        exit_pc: &str,
    ) {
        self.actor_pc_states
            .entry(actor.to_string())
            .or_default()
            .insert(entry_pc.to_string());

        *step_idx += 1;
        let branch_idx = *step_idx;

        // True branch
        if then_actions.is_empty() {
            let action_name = self.disambiguate_action_name(&format!(
                "{}CondTrue_{}",
                capitalize(actor),
                branch_idx
            ));
            self.actions.push(FlatAction {
                name: action_name,
                pc_guard: entry_pc.to_string(),
                pc_next: exit_pc.to_string(),
                actor: actor.to_string(),
                updates: Vec::new(),
                modified_vars: BTreeSet::new(),
                comment: format!("condition true: {condition}"),
                guard: None, // condition: {condition} (unresolved — both branches enabled)
                fairness: FairnessKind::Weak,
            });
        } else {
            let true_entry = format!("{}_{}_true", actor, branch_idx);
            self.actor_pc_states
                .entry(actor.to_string())
                .or_default()
                .insert(true_entry.clone());

            let action_name = self.disambiguate_action_name(&format!(
                "{}CondTrue_{}",
                capitalize(actor),
                branch_idx
            ));
            self.actions.push(FlatAction {
                name: action_name,
                pc_guard: entry_pc.to_string(),
                pc_next: true_entry.clone(),
                actor: actor.to_string(),
                updates: Vec::new(),
                modified_vars: BTreeSet::new(),
                comment: format!("condition true: {condition}"),
                guard: None, // condition: {condition} (unresolved — both branches enabled)
                fairness: FairnessKind::Weak,
            });

            self.flatten_actor_actions(then_actions, actor, step_idx, &true_entry, exit_pc);
        }

        // False branch
        if else_actions.is_empty() {
            let action_name = self.disambiguate_action_name(&format!(
                "{}CondFalse_{}",
                capitalize(actor),
                branch_idx
            ));
            self.actions.push(FlatAction {
                name: action_name,
                pc_guard: entry_pc.to_string(),
                pc_next: exit_pc.to_string(),
                actor: actor.to_string(),
                updates: Vec::new(),
                modified_vars: BTreeSet::new(),
                comment: format!("condition false: NOT ({condition})"),
                guard: None, // condition: NOT ({condition}) (unresolved — both branches enabled)
                fairness: FairnessKind::Weak,
            });
        } else {
            let false_entry = format!("{}_{}_false", actor, branch_idx);
            self.actor_pc_states
                .entry(actor.to_string())
                .or_default()
                .insert(false_entry.clone());

            let action_name = self.disambiguate_action_name(&format!(
                "{}CondFalse_{}",
                capitalize(actor),
                branch_idx
            ));
            self.actions.push(FlatAction {
                name: action_name,
                pc_guard: entry_pc.to_string(),
                pc_next: false_entry.clone(),
                actor: actor.to_string(),
                updates: Vec::new(),
                modified_vars: BTreeSet::new(),
                comment: format!("condition false: NOT ({condition})"),
                guard: None, // condition: NOT ({condition}) (unresolved — both branches enabled)
                fairness: FairnessKind::Weak,
            });

            self.flatten_actor_actions(else_actions, actor, step_idx, &false_entry, exit_pc);
        }
    }

    /// Flatten StepActions (from an AtomicStep's inlined ProtocolStep) into FlatActions.
    /// This reuses the same logic patterns as emit_concurrent_tla.rs but adapted for
    /// the composed context.
    fn flatten_step_actions(
        &mut self,
        actions: &[StepAction],
        actor: &str,
        fn_prefix: &str,
        default_span: &str,
        step_idx: &mut usize,
        entry_pc: &str,
        exit_pc: &str,
    ) {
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
                        _ => format!("{}{}", capitalize(method), place_camel),
                    };
                    let action_name = self.disambiguate_action_name(&format!(
                        "{}{}",
                        capitalize(actor),
                        method_desc
                    ));

                    let next_pc = if is_last {
                        exit_pc.to_string()
                    } else {
                        let pc = format!("{}_{}_{}", actor, fn_prefix, step_idx);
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
                            let val = resolve_atomic_value(value.as_deref(), &tla_type);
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
                            let swap_val = resolve_atomic_value(value.as_deref(), &tla_type);
                            updates.push(format!("{tla_var}' = {swap_val}"));
                            modified.insert(tla_var.clone());
                        }
                        "compare_exchange" | "compare_exchange_weak" => {
                            let expected = default_init_for_type(&tla_type);
                            let new_val = swap_value_for_type(&tla_type);
                            if *has_return {
                                let local = self.ensure_local_var(
                                    actor,
                                    &format!("cas_{}_ok", self.map_place_name(place)),
                                    "BOOLEAN",
                                );
                                if let Some(label) = return_label {
                                    self.label_to_local.insert(
                                        label.clone(),
                                        (local.clone(), "BOOLEAN".to_string()),
                                    );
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
                        "{}.{}({ordering}) on `{place}`  [{span}]",
                        atomic_type, method
                    );

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_pc.clone(),
                        actor: actor.to_string(),
                        updates,
                        modified_vars: modified,
                        comment,
                        guard: None,
                        fairness: FairnessKind::Weak,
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
                        let pc = format!("{}_{}_{}", actor, fn_prefix, step_idx);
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

                    self.actions.push(FlatAction {
                        name: action_name,
                        pc_guard: current_pc.clone(),
                        pc_next: next_pc.clone(),
                        actor: actor.to_string(),
                        updates,
                        modified_vars: modified,
                        comment: format!("{description}  [{span}]"),
                        guard: None,
                        fairness: FairnessKind::Weak,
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
                    let branch_idx = *step_idx;

                    let converge_pc = if is_last {
                        exit_pc.to_string()
                    } else {
                        let pc = format!("{}_{}_{}", actor, fn_prefix, branch_idx);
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

                    let guard_local_info = source_label
                        .as_ref()
                        .and_then(|lbl| self.label_to_local.get(lbl))
                        .cloned();

                    let true_guard =
                        build_branch_guard(condition, true, guard_local_info.as_ref());
                    let false_guard =
                        build_branch_guard(condition, false, guard_local_info.as_ref());

                    // True branch
                    if !true_actions.is_empty() {
                        let true_entry = format!(
                            "{}_{}_true_{}",
                            actor, fn_prefix, branch_idx
                        );
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(true_entry.clone());

                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchTrue_{}",
                            capitalize(actor),
                            branch_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: true_entry.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is TRUE"),
                            guard: Some(true_guard.clone()),
                            fairness: FairnessKind::Weak,
                        });

                        let mut true_step = *step_idx;
                        self.flatten_step_actions(
                            true_actions,
                            actor,
                            &format!("{fn_prefix}_t{branch_idx}"),
                            default_span,
                            &mut true_step,
                            &true_entry,
                            &converge_pc,
                        );
                    } else {
                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchTrue_{}",
                            capitalize(actor),
                            branch_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: converge_pc.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is TRUE (no-op)"),
                            guard: Some(true_guard.clone()),
                            fairness: FairnessKind::Weak,
                        });
                    }

                    // False branch
                    if !false_actions.is_empty() {
                        let false_entry = format!(
                            "{}_{}_false_{}",
                            actor, fn_prefix, branch_idx
                        );
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(false_entry.clone());

                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchFalse_{}",
                            capitalize(actor),
                            branch_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: false_entry.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is FALSE"),
                            guard: Some(false_guard.clone()),
                            fairness: FairnessKind::Weak,
                        });

                        let mut false_step = *step_idx;
                        self.flatten_step_actions(
                            false_actions,
                            actor,
                            &format!("{fn_prefix}_f{branch_idx}"),
                            default_span,
                            &mut false_step,
                            &false_entry,
                            &converge_pc,
                        );
                    } else {
                        let guard_name = self.disambiguate_action_name(&format!(
                            "{}BranchFalse_{}",
                            capitalize(actor),
                            branch_idx
                        ));
                        self.actions.push(FlatAction {
                            name: guard_name,
                            pc_guard: current_pc.clone(),
                            pc_next: converge_pc.clone(),
                            actor: actor.to_string(),
                            updates: Vec::new(),
                            modified_vars: BTreeSet::new(),
                            comment: format!("branch: {condition} is FALSE (no-op)"),
                            guard: Some(false_guard.clone()),
                            fairness: FairnessKind::Weak,
                        });
                    }

                    current_pc = converge_pc;
                }

                StepAction::InlinedCall {
                    callee_actions,
                    callee_name,
                    ..
                } => {
                    let callee_prefix = format!(
                        "{}_{}",
                        fn_prefix,
                        short_function_name(callee_name)
                    );
                    let callee_exit = if is_last {
                        exit_pc.to_string()
                    } else {
                        *step_idx += 1;
                        let pc = format!("{}_{}_{}", actor, fn_prefix, step_idx);
                        self.actor_pc_states
                            .entry(actor.to_string())
                            .or_default()
                            .insert(pc.clone());
                        pc
                    };
                    self.flatten_step_actions(
                        callee_actions,
                        actor,
                        &callee_prefix,
                        default_span,
                        step_idx,
                        &current_pc,
                        &callee_exit,
                    );
                    current_pc = callee_exit;
                }
            }
        }
    }

    // -------------------------------------------------------------------
    // Helper methods
    // -------------------------------------------------------------------

    /// Resolve a channel_type string to (var_name, capacity_const).
    fn resolve_channel(&mut self, channel_type: &str) -> (String, String) {
        // Try exact match first.
        if let Some(info) = self.channel_vars.get(channel_type) {
            return (info.var_name.clone(), info.capacity_const.clone());
        }
        // Try substring match.
        for (name, info) in &self.channel_vars {
            if name.contains(channel_type) || channel_type.contains(name.as_str()) {
                return (info.var_name.clone(), info.capacity_const.clone());
            }
        }
        // Fallback: synthesize from the type name and register it as a channel
        // so it gets declared as a TLA+ VARIABLE.
        let var_name = sanitize_channel_name(channel_type);
        let cap_const = format!("{}_CAP", var_name.to_uppercase());
        self.channel_vars.insert(
            channel_type.to_string(),
            ChannelInfo {
                var_name: var_name.clone(),
                item_type: "Opaque".to_string(),
                capacity: None,
                capacity_const: cap_const.clone(),
            },
        );
        eprintln!(
            "chronicle-composed: synthesized channel '{}' (var={}, cap={})",
            channel_type, var_name, cap_const
        );
        (var_name, cap_const)
    }

    fn resolve_shared_var_name(&self, place: &str) -> String {
        if let Some(name) = self.shared_var_names.get(place) {
            return name.clone();
        }
        sanitize_tla_name(place)
    }

    fn map_place_name(&self, place: &str) -> String {
        let raw = sanitize_tla_name(place);
        self.protocol
            .var_mapping
            .get(&raw)
            .cloned()
            .unwrap_or(raw)
    }

    fn ensure_local_var(&mut self, actor: &str, base_name: &str, tla_type: &str) -> String {
        let clean_name: String = base_name
            .chars()
            .filter(|c| c.is_alphanumeric() || *c == '_')
            .collect();
        let clean_name = if clean_name.is_empty() {
            "local_var".to_string()
        } else {
            clean_name
        };

        // Always scope local vars by actor to avoid cross-actor name
        // collisions in TLA+ VARIABLES declarations.
        let scoped_name = format!("{actor}_{clean_name}");

        // Check if this actor already has this local var.
        for lv in &self.local_vars {
            if lv.actor == actor && lv.name == scoped_name {
                return lv.name.clone();
            }
        }

        let init = default_init_for_type(tla_type);
        self.local_vars.push(LocalVar {
            name: scoped_name.clone(),
            tla_type: tla_type.to_string(),
            init,
            actor: actor.to_string(),
        });
        scoped_name
    }

    fn disambiguate_action_name(&mut self, base: &str) -> String {
        if self.used_action_names.insert(base.to_string()) {
            // First use of this name — no suffix needed.
            let count = self.action_name_counts.entry(base.to_string()).or_insert(0);
            *count += 1;
            return base.to_string();
        }
        // Name collision — generate a unique suffix using the counter.
        let count = self.action_name_counts.entry(base.to_string()).or_insert(1);
        *count += 1;
        let candidate = format!("{base}_{count}");
        self.used_action_names.insert(candidate.clone());
        candidate
    }

    // -------------------------------------------------------------------
    // Emission pass
    // -------------------------------------------------------------------

    fn emit(&self) -> String {
        let mut out = String::with_capacity(16384);

        self.emit_header(&mut out);
        self.emit_constants(&mut out);
        self.emit_variables(&mut out);
        self.emit_type_ok(&mut out);
        self.emit_init(&mut out);
        self.emit_actions(&mut out);
        self.emit_channel_bounds(&mut out);
        self.emit_next(&mut out);
        self.emit_fairness(&mut out);
        self.emit_spec(&mut out);
        self.emit_properties(&mut out);

        out.push_str("====\n");
        out
    }

    fn emit_header(&self, out: &mut String) {
        let _ = writeln!(out, "---- MODULE {}_Composed ----", self.protocol.name);
        let _ = writeln!(
            out,
            "\\* Auto-generated composed TLA+ specification from actor model extraction."
        );
        let _ = writeln!(out, "\\* DO NOT EDIT -- regenerate from source.");
        let _ = writeln!(out, "\\*");
        let _ = writeln!(out, "\\* Protocol: {}", self.protocol.name);
        let _ = writeln!(out, "\\* Actors: {}", self.actor_models.len());
        let _ = writeln!(out, "\\* Channels: {}", self.channels.len());
        for am in self.actor_models {
            let _ = writeln!(
                out,
                "\\*   Actor '{}': entry={}, loop={}, {} actions",
                am.name,
                am.entry_fn,
                am.is_loop,
                am.loop_body.len()
            );
        }
        for ch in self.channels {
            let _ = writeln!(
                out,
                "\\*   Channel '{}': type={}, capacity={:?}",
                ch.name, ch.item_type, ch.capacity
            );
        }
        let _ = writeln!(out);
        // Include Integers module if any variable has type Int.
        let needs_integers = self
            .shared_var_types
            .values()
            .any(|t| t == "Int")
            || self.local_vars.iter().any(|lv| lv.tla_type == "Int");
        if needs_integers {
            let _ = writeln!(out, "EXTENDS Naturals, Integers, FiniteSets, Sequences");
        } else {
            let _ = writeln!(out, "EXTENDS Naturals, FiniteSets, Sequences");
        }
        let _ = writeln!(out);
    }

    fn emit_constants(&self, out: &mut String) {
        let mut constants: Vec<(String, String)> = Vec::new();

        // Channel capacity constants.
        for (_name, info) in &self.channel_vars {
            let default = info.capacity.map_or("2".to_string(), |c| c.to_string());
            constants.push((info.capacity_const.clone(), default));
        }

        // Protocol-defined constants.
        for (name, default) in &self.protocol.constants {
            if !constants.iter().any(|(n, _)| n == name) {
                constants.push((name.clone(), default.clone()));
            }
        }

        // Multi-instance actor instance counts.
        for (_, instances) in &self.multi_instance_actors {
            if instances != "1"
                && !instances.chars().all(|c| c.is_ascii_digit())
                && !constants.iter().any(|(n, _)| n == instances)
            {
                constants.push((instances.clone(), "2".to_string()));
            }
        }

        if constants.is_empty() {
            return;
        }

        for (name, default) in &constants {
            let _ = writeln!(out, "\\* {name} default: {default}");
        }
        let _ = write!(out, "CONSTANTS\n  ");
        let names: Vec<&str> = constants.iter().map(|(n, _)| n.as_str()).collect();
        let _ = writeln!(out, "{}", names.join(",\n  "));
        let _ = writeln!(out);

        // Derived instance sets.
        for (actor, instances) in &self.multi_instance_actors {
            let set_name = format!("{}s", capitalize(actor));
            let _ = writeln!(out, "{set_name} == 1..{instances}");
        }
        if !self.multi_instance_actors.is_empty() {
            let _ = writeln!(out);
        }
    }

    fn emit_variables(&self, out: &mut String) {
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Variables");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);
        let _ = writeln!(out, "VARIABLES");

        let all_vars = self.all_variable_names();
        for (i, (name, comment)) in all_vars.iter().enumerate() {
            let comma = if i + 1 < all_vars.len() { "," } else { "" };
            let _ = writeln!(out, "  {name}{comma}  \\* {comment}");
        }
        let _ = writeln!(out);

        let var_names: Vec<&str> = all_vars.iter().map(|(n, _)| n.as_str()).collect();
        let _ = writeln!(out, "vars == <<{}>>", var_names.join(", "));
        let _ = writeln!(out);
    }

    fn emit_type_ok(&self, out: &mut String) {
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Type invariant");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);
        let _ = writeln!(out, "TypeOK ==");

        // Shared variables.
        for (name, tla_type) in &self.shared_var_types {
            let _ = writeln!(out, "  /\\ {name} \\in {tla_type}");
        }

        // Channel variables: Seq of items bounded by capacity.
        for (_name, info) in &self.channel_vars {
            let _ = writeln!(
                out,
                "  /\\ Len({}) <= {}",
                info.var_name, info.capacity_const
            );
        }

        // Per-actor PCs.
        for (actor, pc_states) in &self.actor_pc_states {
            let pc_var = format!("{actor}_pc");
            let states_str = pc_states
                .iter()
                .map(|s| format!("\"{s}\""))
                .collect::<Vec<_>>()
                .join(", ");

            if let Some(_) = self.multi_instance_actors.get(actor) {
                let set_name = format!("{}s", capitalize(actor));
                let _ = writeln!(
                    out,
                    "  /\\ {pc_var} \\in [{set_name} -> {{{states_str}}}]"
                );
            } else {
                let _ = writeln!(out, "  /\\ {pc_var} \\in {{{states_str}}}");
            }
        }

        // Local variables.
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
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Initial state");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);
        let _ = writeln!(out, "Init ==");

        // Shared variables.
        for (name, init) in &self.shared_var_inits {
            let _ = writeln!(out, "  /\\ {name} = {init}");
        }

        // Channels: start empty.
        for (_name, info) in &self.channel_vars {
            let _ = writeln!(out, "  /\\ {} = <<>>", info.var_name);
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

        // Local variables.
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
        let mut by_actor: BTreeMap<&str, Vec<&FlatAction>> = BTreeMap::new();
        for action in &self.actions {
            by_actor.entry(&action.actor).or_default().push(action);
        }

        let all_var_names: Vec<String> = self
            .all_variable_names()
            .into_iter()
            .map(|(n, _)| n)
            .collect();

        for (actor, actor_actions) in &by_actor {
            let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
            let _ = writeln!(out, "\\* {actor} actions");
            let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
            let _ = writeln!(out);

            let is_multi = self.multi_instance_actors.contains_key(*actor);
            let pc_var = format!("{actor}_pc");

            for action in actor_actions {
                let _ = writeln!(out, "\\* {}", action.comment);

                if is_multi {
                    let _ = writeln!(out, "{}(p) ==", action.name);
                } else {
                    let _ = writeln!(out, "{} ==", action.name);
                }

                // PC guard.
                if is_multi {
                    let _ = writeln!(out, "  /\\ {pc_var}[p] = \"{}\"", action.pc_guard);
                } else {
                    let _ = writeln!(out, "  /\\ {pc_var} = \"{}\"", action.pc_guard);
                }

                // Additional guard.
                if let Some(ref guard) = action.guard {
                    let _ = writeln!(out, "  /\\ {guard}");
                }

                // State updates.
                for update in &action.updates {
                    let _ = writeln!(out, "  /\\ {update}");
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

                // UNCHANGED.
                let unchanged = self.compute_unchanged(action, &all_var_names);
                if !unchanged.is_empty() {
                    let _ = writeln!(out, "  /\\ UNCHANGED <<{}>>", unchanged.join(", "));
                }

                let _ = writeln!(out);
            }
        }
    }

    fn emit_channel_bounds(&self, out: &mut String) {
        if self.channel_vars.is_empty() {
            return;
        }

        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Channel bounds invariant");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);
        let _ = writeln!(out, "ChannelBounds ==");

        for (_name, info) in &self.channel_vars {
            let _ = writeln!(
                out,
                "  /\\ Len({}) <= {}",
                info.var_name, info.capacity_const
            );
        }
        let _ = writeln!(out);
    }

    fn emit_next(&self, out: &mut String) {
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Next-state relation");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);

        let mut by_actor: BTreeMap<&str, Vec<&FlatAction>> = BTreeMap::new();
        for action in &self.actions {
            by_actor.entry(&action.actor).or_default().push(action);
        }

        // Per-actor composite actions.
        for (actor, actor_actions) in &by_actor {
            let is_multi = self.multi_instance_actors.contains_key(*actor);
            let composite = format!("{}Action", capitalize(actor));

            if is_multi {
                let _ = writeln!(out, "{composite}(p) ==");
            } else {
                let _ = writeln!(out, "{composite} ==");
            }

            for (i, action) in actor_actions.iter().enumerate() {
                let disj = if i == 0 { "  \\/" } else { "  \\/" };
                if is_multi {
                    let _ = writeln!(out, "{disj} {}(p)", action.name);
                } else {
                    let _ = writeln!(out, "{disj} {}", action.name);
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
            let disj = if first { "  \\/" } else { "  \\/" };
            first = false;

            if is_multi {
                let set_name = format!("{}s", capitalize(actor));
                let _ = writeln!(out, "{disj} \\E p \\in {set_name} : {composite}(p)");
            } else {
                let _ = writeln!(out, "{disj} {composite}");
            }
        }
        let _ = writeln!(out);
    }

    fn emit_fairness(&self, out: &mut String) {
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Fairness");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);
        let _ = writeln!(out, "Fairness ==");

        let mut by_actor: BTreeMap<&str, Vec<&FlatAction>> = BTreeMap::new();
        for action in &self.actions {
            by_actor.entry(&action.actor).or_default().push(action);
        }

        let mut first_line = true;
        for (actor, actor_actions) in &by_actor {
            let is_multi = self.multi_instance_actors.contains_key(*actor);

            if is_multi {
                let set_name = format!("{}s", capitalize(actor));
                let conj = if first_line { "/\\" } else { "/\\" };
                let _ = writeln!(out, "  {conj} \\A p \\in {set_name} :");
                for action in actor_actions {
                    match action.fairness {
                        FairnessKind::Weak => {
                            let _ = writeln!(
                                out,
                                "       /\\ WF_vars({}(p))",
                                action.name
                            );
                        }
                        FairnessKind::Strong => {
                            let _ = writeln!(
                                out,
                                "       /\\ SF_vars({}(p))",
                                action.name
                            );
                        }
                        FairnessKind::None => {
                            let _ = writeln!(
                                out,
                                "       \\* no fairness: {}(p)",
                                action.name
                            );
                        }
                    }
                }
                first_line = false;
            } else {
                for action in actor_actions {
                    let conj = if first_line { "/\\" } else { "/\\" };
                    match action.fairness {
                        FairnessKind::Weak => {
                            let _ = writeln!(out, "  {conj} WF_vars({})", action.name);
                        }
                        FairnessKind::Strong => {
                            let _ = writeln!(out, "  {conj} SF_vars({})", action.name);
                        }
                        FairnessKind::None => {
                            let _ = writeln!(
                                out,
                                "  \\* no fairness: {}",
                                action.name
                            );
                        }
                    }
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

        // Collect all known variable/operator names so we can skip properties
        // that reference undefined identifiers.
        let mut known_names: BTreeSet<String> = BTreeSet::new();
        for name in self.shared_var_types.keys() {
            known_names.insert(name.clone());
        }
        for (_name, info) in &self.channel_vars {
            known_names.insert(info.var_name.clone());
        }
        for lv in &self.local_vars {
            known_names.insert(lv.name.clone());
        }
        // PC variables.
        for actor in self.actor_pc_states.keys() {
            known_names.insert(format!("{actor}_pc"));
        }
        // Constants.
        for (name, _) in &self.protocol.constants {
            known_names.insert(name.clone());
        }
        // Standard TLA+ operators / keywords that are always available.
        for kw in &[
            "TRUE", "FALSE", "BOOLEAN", "Nat", "Int", "Len", "UNCHANGED",
            "SUBSET", "UNION", "DOMAIN", "Append", "Head", "Tail",
            "Cardinality", "CHOOSE", "ENABLED", "EXCEPT", "IF", "THEN",
            "ELSE", "LET", "IN", "LAMBDA",
        ] {
            known_names.insert(kw.to_string());
        }

        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out, "\\* Properties");
        let _ = writeln!(out, "\\* -----------------------------------------------------------------------");
        let _ = writeln!(out);

        for (name, formula) in &self.protocol.properties {
            // Extract identifiers from the formula and check if any are
            // unknown. An identifier is a sequence of word characters that
            // is not a number literal and not a TLA+ keyword/operator.
            let has_unknown_ref = formula
                .split(|c: char| !c.is_alphanumeric() && c != '_')
                .filter(|w| !w.is_empty() && !w.chars().next().unwrap().is_ascii_digit())
                .any(|ident| {
                    // Skip TLA+ operators/keywords.
                    let is_tla_builtin = matches!(
                        ident,
                        "A" | "E" | "TRUE" | "FALSE" | "BOOLEAN" | "Nat" | "Int"
                            | "Len" | "UNCHANGED" | "SUBSET" | "UNION" | "DOMAIN"
                            | "Append" | "Head" | "Tail" | "Cardinality"
                            | "CHOOSE" | "ENABLED" | "EXCEPT" | "IF" | "THEN"
                            | "ELSE" | "LET" | "IN" | "LAMBDA" | "r" | "i"
                            | "x" | "y" | "n" | "responded" | "in"
                    );
                    if is_tla_builtin {
                        return false;
                    }
                    !known_names.contains(ident)
                });

            if has_unknown_ref {
                let _ = writeln!(
                    out,
                    "\\* {name} == {formula}  \\* SKIPPED: references undefined variables"
                );
                eprintln!(
                    "chronicle-composed: property '{name}' skipped (references undefined variables)"
                );
            } else {
                let _ = writeln!(out, "{name} == {formula}");
            }
            let _ = writeln!(out);
        }
    }

    // -------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------

    fn all_variable_names(&self) -> Vec<(String, String)> {
        let mut vars = Vec::new();

        // Shared atomic variables.
        for (name, tla_type) in &self.shared_var_types {
            vars.push((name.clone(), format!("{tla_type} -- shared atomic")));
        }

        // Channel variables.
        for (name, info) in &self.channel_vars {
            vars.push((
                info.var_name.clone(),
                format!("Seq -- channel '{name}' ({}, cap={})", info.item_type, info.capacity_const),
            ));
        }

        // Per-actor PCs.
        for (actor, _) in &self.actor_pc_states {
            let pc_var = format!("{actor}_pc");
            vars.push((pc_var, format!("{actor} program counter")));
        }

        // Local variables.
        for lv in &self.local_vars {
            vars.push((
                lv.name.clone(),
                format!("{} -- {}'s local", lv.tla_type, lv.actor),
            ));
        }

        vars
    }

    fn compute_unchanged(&self, action: &FlatAction, all_vars: &[String]) -> Vec<String> {
        let pc_var = format!("{}_pc", action.actor);
        let mut unchanged = Vec::new();
        for var in all_vars {
            if *var == pc_var {
                continue;
            }
            if action.modified_vars.contains(var) {
                continue;
            }
            unchanged.push(var.clone());
        }
        unchanged
    }
}

// ---------------------------------------------------------------------------
// Pure helper functions
// ---------------------------------------------------------------------------

/// Sanitize a MIR place description into a valid TLA+ identifier.
fn sanitize_tla_name(place: &str) -> String {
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

    let s = s.strip_prefix("self.").unwrap_or(&s);
    let s = s.strip_prefix("self_").unwrap_or(s);

    // Strip `_N.` local variable prefixes.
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

    // Take last dot-separated segment.
    let s = if let Some(pos) = s.rfind('.') {
        &s[pos + 1..]
    } else {
        s
    };

    let s = s.replace('.', "_");
    let sanitized: String = s
        .chars()
        .filter(|c| c.is_alphanumeric() || *c == '_')
        .collect();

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

/// Sanitize a channel name into a TLA+ variable name.
fn sanitize_channel_name(name: &str) -> String {
    let sanitized: String = name
        .chars()
        .map(|c| if c.is_alphanumeric() || c == '_' { c } else { '_' })
        .collect();
    if sanitized.is_empty() {
        "channel".to_string()
    } else {
        sanitized
    }
}

fn atomic_type_to_tla(atomic_type: &str) -> String {
    match atomic_type {
        "AtomicBool" => "BOOLEAN".to_string(),
        "AtomicU8" | "AtomicU16" | "AtomicU32" | "AtomicU64" | "AtomicUsize" => "Nat".to_string(),
        "AtomicI8" | "AtomicI16" | "AtomicI32" | "AtomicI64" | "AtomicIsize" => "Int".to_string(),
        _ => "Nat".to_string(),
    }
}

fn default_init_for_type(tla_type: &str) -> String {
    match tla_type {
        "BOOLEAN" => "FALSE".to_string(),
        "Nat" => "0".to_string(),
        "Int" => "0".to_string(),
        _ => {
            if tla_type.contains("..") {
                "0".to_string()
            } else {
                "FALSE".to_string()
            }
        }
    }
}

fn swap_value_for_type(tla_type: &str) -> &'static str {
    match tla_type {
        "BOOLEAN" => "TRUE",
        _ => "1",
    }
}

/// Resolve an extracted atomic value to a valid TLA+ expression.
///
/// When the MIR extractor cannot resolve the concrete value (returning `None`
/// or `"unknown"`), we substitute a type-appropriate default. For BOOLEAN
/// variables the default is `FALSE`; for Nat/Int it is `0`. This prevents the
/// invalid TLA+ token `unknown` from appearing in the generated spec.
fn resolve_atomic_value(extracted: Option<&str>, tla_type: &str) -> String {
    match extracted {
        Some("true") => "TRUE".to_string(),
        Some("false") => "FALSE".to_string(),
        Some("unknown") | None => default_init_for_type(tla_type),
        Some(other) => {
            // Guard against any other unresolvable sentinel that might slip
            // through — if the value doesn't look like a valid TLA+ token
            // (starts with a letter but isn't a known TLA+ keyword/identifier),
            // fall back to the type default.
            if other.starts_with(|c: char| c.is_ascii_digit() || c == '-')
                || other == "TRUE"
                || other == "FALSE"
            {
                other.to_string()
            } else {
                // Likely an unresolved MIR placeholder — use type default.
                default_init_for_type(tla_type)
            }
        }
    }
}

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

fn capitalize_snake(s: &str) -> String {
    s.split(|c: char| c == '_' || c == '.')
        .filter(|part| !part.is_empty())
        .map(capitalize)
        .collect()
}

fn short_function_name(name: &str) -> String {
    name.rsplit("::").next().unwrap_or(name).to_string()
}

// ---------------------------------------------------------------------------
// Deep pruning: remove AtomicSteps that don't touch protocol-relevant vars
// ---------------------------------------------------------------------------

/// Check whether a StepAction tree contains any atomic op that touches a
/// protocol-relevant shared variable.
fn step_actions_relevant(
    actions: &[StepAction],
    relevant_vars: &BTreeSet<String>,
    var_mapping: &HashMap<String, String>,
) -> bool {
    for action in actions {
        match action {
            StepAction::AtomicOp { place, .. } => {
                let sanitized = sanitize_tla_name(place);
                let mapped = var_mapping
                    .get(&sanitized)
                    .cloned()
                    .unwrap_or_else(|| sanitized.clone());
                if relevant_vars.contains(&mapped) || relevant_vars.contains(&sanitized) {
                    return true;
                }
            }
            StepAction::Branch {
                true_actions,
                false_actions,
                ..
            } => {
                if step_actions_relevant(true_actions, relevant_vars, var_mapping)
                    || step_actions_relevant(false_actions, relevant_vars, var_mapping)
                {
                    return true;
                }
            }
            StepAction::InlinedCall {
                callee_actions, ..
            } => {
                if step_actions_relevant(callee_actions, relevant_vars, var_mapping) {
                    return true;
                }
            }
            StepAction::SideEffect { .. } => {
                // Side effects (channel.send, fd.write) are always relevant.
                return true;
            }
        }
    }
    false
}

/// Recursively prune an actor action tree, removing AtomicStep actions
/// whose operations don't touch protocol-relevant variables.
fn prune_actor_actions(
    actions: &[ActorAction],
    relevant_vars: &BTreeSet<String>,
    var_mapping: &HashMap<String, String>,
    pruned_count: &mut usize,
    kept_count: &mut usize,
) -> Vec<ActorAction> {
    let mut result = Vec::new();

    for action in actions {
        match action {
            ActorAction::AtomicStep {
                function_name,
                actions: step_actions,
                span,
            } => {
                if step_actions_relevant(step_actions, relevant_vars, var_mapping) {
                    // Keep, but also prune the step_actions tree itself:
                    // remove InlinedCalls and Branches that only contain irrelevant atomics.
                    let pruned_steps = prune_step_actions(step_actions, relevant_vars, var_mapping);
                    result.push(ActorAction::AtomicStep {
                        function_name: function_name.clone(),
                        actions: pruned_steps,
                        span: span.clone(),
                    });
                    *kept_count += 1;
                } else {
                    *pruned_count += 1;
                    // Skip entirely.
                }
            }
            ActorAction::Dispatch {
                discriminant,
                arms,
                span,
            } => {
                let pruned_arms: Vec<DispatchArm> = arms
                    .iter()
                    .map(|arm| DispatchArm {
                        label: arm.label.clone(),
                        actions: prune_actor_actions(
                            &arm.actions,
                            relevant_vars,
                            var_mapping,
                            pruned_count,
                            kept_count,
                        ),
                    })
                    .collect();
                // Keep the dispatch even if some arms are now empty -- they
                // represent valid non-deterministic choices.
                if pruned_arms.iter().any(|a| !a.actions.is_empty()) {
                    result.push(ActorAction::Dispatch {
                        discriminant: discriminant.clone(),
                        arms: pruned_arms,
                        span: span.clone(),
                    });
                }
            }
            ActorAction::Conditional {
                condition,
                then_actions,
                else_actions,
                span,
            } => {
                let pruned_then = prune_actor_actions(
                    then_actions,
                    relevant_vars,
                    var_mapping,
                    pruned_count,
                    kept_count,
                );
                let pruned_else = prune_actor_actions(
                    else_actions,
                    relevant_vars,
                    var_mapping,
                    pruned_count,
                    kept_count,
                );
                if !pruned_then.is_empty() || !pruned_else.is_empty() {
                    result.push(ActorAction::Conditional {
                        condition: condition.clone(),
                        then_actions: pruned_then,
                        else_actions: pruned_else,
                        span: span.clone(),
                    });
                }
            }
            // ChannelRecv, ChannelSend, BlockingSyscall, PlainCall are always kept.
            other => {
                result.push(other.clone());
            }
        }
    }

    result
}

/// Prune step actions tree to remove sub-trees that only contain irrelevant atomics.
fn prune_step_actions(
    actions: &[StepAction],
    relevant_vars: &BTreeSet<String>,
    var_mapping: &HashMap<String, String>,
) -> Vec<StepAction> {
    let mut result = Vec::new();

    for action in actions {
        match action {
            StepAction::AtomicOp { place, .. } => {
                let sanitized = sanitize_tla_name(place);
                let mapped = var_mapping
                    .get(&sanitized)
                    .cloned()
                    .unwrap_or_else(|| sanitized.clone());
                if relevant_vars.contains(&mapped) || relevant_vars.contains(&sanitized) {
                    result.push(action.clone());
                }
                // Otherwise: irrelevant atomic op, skip it.
            }
            StepAction::Branch {
                condition,
                source_label,
                true_actions,
                false_actions,
                bb,
            } => {
                let pruned_true = prune_step_actions(true_actions, relevant_vars, var_mapping);
                let pruned_false = prune_step_actions(false_actions, relevant_vars, var_mapping);
                if !pruned_true.is_empty() || !pruned_false.is_empty() {
                    result.push(StepAction::Branch {
                        condition: condition.clone(),
                        source_label: source_label.clone(),
                        true_actions: pruned_true,
                        false_actions: pruned_false,
                        bb: *bb,
                    });
                }
            }
            StepAction::InlinedCall {
                callee_name,
                callee_actions,
                bb,
            } => {
                let pruned = prune_step_actions(callee_actions, relevant_vars, var_mapping);
                if !pruned.is_empty() {
                    result.push(StepAction::InlinedCall {
                        callee_name: callee_name.clone(),
                        callee_actions: pruned,
                        bb: *bb,
                    });
                }
            }
            StepAction::SideEffect { .. } => {
                // Always relevant.
                result.push(action.clone());
            }
        }
    }

    result
}

/// Extract a short suffix from a TLA+ action name for merged action naming.
/// E.g. "ReactorSwapPending" -> "SwapPending", "WorkerLoadTimedOut_2" -> "LoadTimedOut_2"
fn short_action_suffix(name: &str) -> &str {
    // Strip the actor prefix (e.g. "Reactor", "Worker") — it's the first
    // uppercase word. Find the second uppercase letter.
    let bytes = name.as_bytes();
    let mut found_first = false;
    for (i, &b) in bytes.iter().enumerate() {
        if b.is_ascii_uppercase() {
            if found_first {
                return &name[i..];
            }
            found_first = true;
        }
    }
    name
}

/// Build a TLA+ guard expression for a branch.
fn build_branch_guard(
    condition: &str,
    is_true_branch: bool,
    local_info: Option<&(String, String)>,
) -> String {
    if let Some((_label, values_str)) = condition.split_once(" == ") {
        let values: Vec<&str> = values_str.split('|').collect();
        let is_bool_values = values.iter().all(|v| *v == "0" || *v == "1");

        if let Some((local_var, tla_type)) = local_info {
            if tla_type == "BOOLEAN" && is_bool_values && values.len() == 1 {
                let val = values[0];
                let tla_val = if val == "0" { "FALSE" } else { "TRUE" };
                if is_true_branch {
                    return format!("{local_var} = {tla_val}");
                } else {
                    let negated = if tla_val == "TRUE" { "FALSE" } else { "TRUE" };
                    return format!("{local_var} = {negated}");
                }
            }

            if values.len() == 1 {
                let val = values[0];
                if is_true_branch {
                    return format!("{local_var} = {val}");
                } else {
                    return format!("{local_var} /= {val}");
                }
            }
        }
    }

    if is_true_branch {
        format!("\\* branch: {condition}")
    } else {
        format!("\\* branch: NOT ({condition})")
    }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;
    use crate::analysis::channels::{ChannelEndpoint, ChannelModel};
    use crate::analysis::concurrent_ops::{ActorAction, ActorModel, StepAction};
    use crate::analysis::shared_vars::SharedVariable;
    use crate::protocol_config::{ActorConfig, Protocol, SharedVarConfig};
    use std::collections::HashMap;

    #[test]
    fn test_composed_spec_basic_structure() {
        // Two actors (producer + consumer), one channel, a few atomic steps.
        let actor_models = vec![
            ActorModel {
                name: "producer".to_string(),
                entry_fn: "crate::producer::run".to_string(),
                is_loop: true,
                loop_body: vec![
                    ActorAction::AtomicStep {
                        function_name: "crate::protocol::swap_pending".to_string(),
                        actions: vec![StepAction::AtomicOp {
                            place: "self.inner.pending".to_string(),
                            atomic_type: "AtomicBool".to_string(),
                            method: "swap".to_string(),
                            ordering: "SeqCst".to_string(),
                            ordering2: None,
                            value: Some("true".to_string()),
                            has_return: true,
                            return_label: Some("swap_result".to_string()),
                            bb: 1,
                            span: "src/test.rs:10".to_string(),
                        }],
                        span: "src/test.rs:10".to_string(),
                    },
                    ActorAction::ChannelSend {
                        channel_type: "work_queue".to_string(),
                        span: "src/test.rs:20".to_string(),
                    },
                ],
                reachable_fns: vec![],
            },
            ActorModel {
                name: "consumer".to_string(),
                entry_fn: "crate::consumer::run".to_string(),
                is_loop: true,
                loop_body: vec![
                    ActorAction::ChannelRecv {
                        channel_type: "work_queue".to_string(),
                        blocking: true,
                        span: "src/test.rs:30".to_string(),
                    },
                    ActorAction::AtomicStep {
                        function_name: "crate::protocol::load_pending".to_string(),
                        actions: vec![StepAction::AtomicOp {
                            place: "self.inner.pending".to_string(),
                            atomic_type: "AtomicBool".to_string(),
                            method: "load".to_string(),
                            ordering: "SeqCst".to_string(),
                            ordering2: None,
                            value: None,
                            has_return: true,
                            return_label: Some("load_result".to_string()),
                            bb: 2,
                            span: "src/test.rs:40".to_string(),
                        }],
                        span: "src/test.rs:40".to_string(),
                    },
                ],
                reachable_fns: vec![],
            },
        ];

        let channels = vec![ChannelModel {
            name: "work_queue".to_string(),
            item_type: "WorkItem".to_string(),
            capacity: Some(4),
            senders: vec![ChannelEndpoint {
                function_name: "crate::producer::run".to_string(),
                span: "src/test.rs:20".to_string(),
            }],
            receivers: vec![ChannelEndpoint {
                function_name: "crate::consumer::run".to_string(),
                span: "src/test.rs:30".to_string(),
            }],
        }];

        let shared_vars = vec![SharedVariable {
            place: "self.inner.pending".to_string(),
            atomic_type: "AtomicBool".to_string(),
            accessed_by: vec![
                "crate::protocol::swap_pending".to_string(),
                "crate::protocol::load_pending".to_string(),
            ],
            methods_used: vec!["swap".to_string(), "load".to_string()],
            orderings_used: vec!["SeqCst".to_string()],
        }];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "producer".to_string(),
            ActorConfig {
                functions: vec!["swap_pending".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );
        actor_map.insert(
            "consumer".to_string(),
            ActorConfig {
                functions: vec!["load_pending".to_string()],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let mut shared = HashMap::new();
        shared.insert(
            "pending".to_string(),
            SharedVarConfig {
                tla_type: "BOOLEAN".to_string(),
                init: "FALSE".to_string(),
            },
        );

        let protocol = Protocol {
            name: "TestProtocol".to_string(),
            actors: vec!["producer".to_string(), "consumer".to_string()],
            actor: actor_map,
            shared,
            side_effects: HashMap::new(),
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: Vec::new(),
            reactor_model: None,
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_composed_spec(&actor_models, &channels, &shared_vars, &protocol);

        // Verify key structural elements are present.
        assert!(
            spec.contains("MODULE TestProtocol_Composed"),
            "spec should contain module name"
        );
        assert!(
            spec.contains("EXTENDS Naturals, FiniteSets, Sequences"),
            "spec should extend standard modules"
        );
        assert!(
            spec.contains("VARIABLES"),
            "spec should have VARIABLES section"
        );
        assert!(
            spec.contains("work_queue"),
            "spec should have work_queue channel variable"
        );
        assert!(
            spec.contains("producer_pc"),
            "spec should have producer PC"
        );
        assert!(
            spec.contains("consumer_pc"),
            "spec should have consumer PC"
        );
        assert!(spec.contains("pending"), "spec should have pending shared var");
        assert!(spec.contains("Init =="), "spec should have Init");
        assert!(spec.contains("Next =="), "spec should have Next");
        assert!(
            spec.contains("work_queue = <<>>"),
            "channels should start empty"
        );
        assert!(
            spec.contains("Append(work_queue,"),
            "producer should append to channel"
        );
        assert!(
            spec.contains("Head(work_queue)"),
            "consumer should read head of channel"
        );
        assert!(
            spec.contains("Tail(work_queue)"),
            "consumer should remove head from channel"
        );
        assert!(
            spec.contains("Fairness =="),
            "spec should have fairness"
        );
        assert!(
            spec.contains("SF_vars("),
            "blocking recv should have strong fairness"
        );
        assert!(
            spec.contains("WF_vars("),
            "non-blocking actions should have weak fairness"
        );
        assert!(
            spec.contains("Spec == Init /\\ [][Next]_vars /\\ Fairness"),
            "spec should have Spec definition"
        );
        assert!(spec.contains("===="), "spec should end with ====");

        // Verify channel bounds invariant.
        assert!(
            spec.contains("ChannelBounds =="),
            "spec should have ChannelBounds invariant"
        );
        assert!(
            spec.contains("WORK_QUEUE_CAP"),
            "spec should use channel capacity constant"
        );
    }

    #[test]
    fn test_sanitize_channel_name() {
        assert_eq!(sanitize_channel_name("work_queue"), "work_queue");
        assert_eq!(sanitize_channel_name("work/tx"), "work_tx");
        assert_eq!(sanitize_channel_name("done-queue"), "done_queue");
    }

    #[test]
    fn test_composed_dispatch_arms() {
        // Actor with a Dispatch action to verify arm generation.
        let actor_models = vec![ActorModel {
            name: "reactor".to_string(),
            entry_fn: "crate::reactor::run".to_string(),
            is_loop: true,
            loop_body: vec![ActorAction::Dispatch {
                discriminant: "channel_id".to_string(),
                arms: vec![
                    DispatchArm {
                        label: "H1".to_string(),
                        actions: vec![],
                    },
                    DispatchArm {
                        label: "H2".to_string(),
                        actions: vec![],
                    },
                ],
                span: "src/test.rs:100".to_string(),
            }],
            reachable_fns: vec![],
        }];

        let mut actor_map = HashMap::new();
        actor_map.insert(
            "reactor".to_string(),
            ActorConfig {
                functions: vec![],
                instances: "1".to_string(),
                entry_fn: None,
                is_loop: false,
            },
        );

        let protocol = Protocol {
            name: "DispatchTest".to_string(),
            actors: vec!["reactor".to_string()],
            actor: actor_map,
            shared: HashMap::new(),
            side_effects: HashMap::new(),
            properties: HashMap::new(),
            constants: HashMap::new(),
            composite_steps: Vec::new(),
            reactor_model: None,
            inlined_branches: HashMap::new(),
            var_mapping: HashMap::new(),
        };

        let spec = generate_composed_spec(&actor_models, &[], &[], &protocol);

        assert!(
            spec.contains("ReactorDispatchH1"),
            "spec should have H1 dispatch arm"
        );
        assert!(
            spec.contains("ReactorDispatchH2"),
            "spec should have H2 dispatch arm"
        );
    }
}
