use rustc_driver::Compilation;
use rustc_hir::def::DefKind;
use rustc_interface::interface;
use rustc_middle::mir::TerminatorKind;
use rustc_middle::ty::TyCtxt;
use std::collections::HashMap;

use crate::analysis;
use crate::analysis::concurrent_ops::ProtocolStep;
use crate::model::ExtractedModel;

pub struct ChronicleCallbacks;

impl rustc_driver::Callbacks for ChronicleCallbacks {
    fn config(&mut self, config: &mut interface::Config) {
        // Use MIR optimization level 0 so the MIR is closer to source.
        // This prevents constant propagation from folding away ordering arguments
        // and keeps the control flow graph more readable.
        config.opts.unstable_opts.mir_opt_level = Some(0);
    }

    fn after_analysis(
        &mut self,
        _compiler: &interface::Compiler,
        tcx: TyCtxt<'_>,
    ) -> Compilation {
        let crate_name = tcx.crate_name(rustc_hir::def_id::LOCAL_CRATE).to_string();
        eprintln!("chronicle-driver: analyzing crate `{crate_name}`");

        let mut model = ExtractedModel::new(crate_name);

        // Pass 1: Extract all steps without callee inlining.
        let mut step_map: HashMap<String, ProtocolStep> = HashMap::new();

        for &def_id in tcx.mir_keys(()) {
            let global_def_id = def_id.to_def_id();

            let def_kind = tcx.def_kind(global_def_id);
            match def_kind {
                DefKind::Fn | DefKind::AssocFn | DefKind::Closure => {}
                _ => continue,
            }

            if !tcx.is_mir_available(global_def_id) {
                continue;
            }

            let body = tcx.optimized_mir(global_def_id);

            // Extract atomic operations (flat list).
            let atomic_ops = analysis::atomic_ops::extract_atomic_ops(tcx, body, def_id);
            model.atomic_ops.extend(atomic_ops);

            // Extract state machine transitions.
            let transitions =
                analysis::state_machines::extract_state_transitions(tcx, body, def_id);
            model.state_transitions.extend(transitions);

            // Extract concurrent protocol steps (pass 1: no callee inlining).
            let step = analysis::concurrent_ops::extract_protocol_step(tcx, body, def_id, None);
            if let Some(step) = step {
                step_map.insert(step.function_name.clone(), step);
            }
        }

        // Pass 2: Re-extract with callee inlining.
        // For each function, check if its MIR calls any function that has a known
        // ProtocolStep. If so, re-extract with the callee map so those calls get
        // their actions spliced inline.
        let callee_map = step_map.clone();
        eprintln!(
            "chronicle-driver: pass 2 callee_map has {} entries: [{}]",
            callee_map.len(),
            callee_map.keys().cloned().collect::<Vec<_>>().join(", "),
        );
        for &def_id in tcx.mir_keys(()) {
            let global_def_id = def_id.to_def_id();

            let def_kind = tcx.def_kind(global_def_id);
            match def_kind {
                DefKind::Fn | DefKind::AssocFn | DefKind::Closure => {}
                _ => continue,
            }

            if !tcx.is_mir_available(global_def_id) {
                continue;
            }

            let body = tcx.optimized_mir(global_def_id);
            let fn_name = tcx.def_path_str(def_id.to_def_id());

            // Check if any Call terminator in this function targets a callee_map key.
            // Also log all callees for closure functions to debug inlining failures.
            let is_closure = def_kind == DefKind::Closure;
            let mut found_callees: Vec<String> = Vec::new();
            let mut has_inlinable_calls = false;
            for bb_data in body.basic_blocks.iter() {
                let Some(ref terminator) = bb_data.terminator else {
                    continue;
                };
                let TerminatorKind::Call { ref func, .. } = terminator.kind else {
                    continue;
                };
                let ty = func.ty(body, tcx);
                let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() else {
                    continue;
                };
                let callee_path = tcx.def_path_str(*callee_did);
                let found = callee_map.contains_key(&callee_path);
                if is_closure {
                    found_callees.push(format!("{callee_path} ({})", if found { "HIT" } else { "miss" }));
                }
                if found {
                    has_inlinable_calls = true;
                }
            }

            if is_closure && !found_callees.is_empty() {
                eprintln!(
                    "chronicle-driver: closure `{fn_name}` callees: [{}]",
                    found_callees.join(", "),
                );
            }

            if has_inlinable_calls {
                let step = analysis::concurrent_ops::extract_protocol_step(
                    tcx, body, def_id, Some(&callee_map),
                );
                if let Some(step) = step {
                    eprintln!(
                        "chronicle-driver: re-extracted `{fn_name}` with callee inlining ({} actions)",
                        step.actions.len()
                    );
                    step_map.insert(fn_name, step);
                } else {
                    eprintln!(
                        "chronicle-driver: re-extracted `{fn_name}` with callee inlining -> None (0 atomics, 0 inlined)",
                    );

                    // Fallback: the callee lookup inside extract_protocol_step may
                    // have failed due to path resolution differences (e.g. generic
                    // instantiation changes the path string). Manually build a step
                    // from inlinable calls we already know exist.
                    if is_closure {
                        let mut fallback_actions = Vec::new();
                        for bb_data in body.basic_blocks.iter() {
                            let Some(ref terminator) = bb_data.terminator else {
                                continue;
                            };
                            let TerminatorKind::Call { ref func, .. } = terminator.kind else {
                                continue;
                            };
                            let ty = func.ty(body, tcx);
                            let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() else {
                                continue;
                            };
                            let callee_path = tcx.def_path_str(*callee_did);
                            if let Some(callee_step) = callee_map.get(&callee_path) {
                                eprintln!(
                                    "chronicle-driver: fallback inlining `{callee_path}` ({} actions) into closure `{fn_name}`",
                                    callee_step.actions.len(),
                                );
                                fallback_actions.push(
                                    analysis::concurrent_ops::StepAction::InlinedCall {
                                        callee_name: callee_path.clone(),
                                        callee_actions: callee_step.actions.clone(),
                                        bb: 0,
                                    },
                                );
                            }
                        }
                        if !fallback_actions.is_empty() {
                            let source_map = tcx.sess.source_map();
                            let fn_span = source_map.span_to_diagnostic_string(body.span);
                            let fallback_step = ProtocolStep {
                                function_name: fn_name.clone(),
                                function_def_id: fn_name.clone(),
                                actions: fallback_actions,
                                self_type: None,
                                span: fn_span,
                            };
                            eprintln!(
                                "chronicle-driver: fallback step for closure `{fn_name}` ({} actions)",
                                fallback_step.actions.len(),
                            );
                            step_map.insert(fn_name, fallback_step);
                        }
                    }
                }
            }
        }

        // Pass 3: Merge closure steps into parent functions.
        //
        // When a closure like `poll_dispatch::{closure#0}::{closure#0}` contains
        // atomics or inlined calls, those actions need to be visible in the parent
        // function's ProtocolStep. The closure is a separate MIR body, so pass 1/2
        // extraction only sees its own basic blocks. This pass merges closure steps
        // into the nearest parent function that has a ProtocolStep.
        //
        // Fix D: Instead of using bb:999999, find the actual Call site BB in the
        // parent's MIR where the closure is referenced as an argument. This places
        // the closure's actions at the correct position in the parent's action sequence.
        let step_keys: Vec<String> = step_map.keys().cloned().collect();
        let mut closures_to_remove: Vec<String> = Vec::new();
        eprintln!("chronicle-driver: pass 3 — {} keys in step_map, {} contain '{{closure'",
            step_keys.len(),
            step_keys.iter().filter(|k| k.contains("::{closure")).count());

        // Build a map from parent function names to their closure Call site BBs.
        // For each parent function, scan its MIR for Call terminators whose args
        // include a closure operand, and record the BB index.
        let mut closure_call_sites: HashMap<String, HashMap<String, u32>> = HashMap::new();
        for &def_id in tcx.mir_keys(()) {
            let global_def_id = def_id.to_def_id();
            let def_kind = tcx.def_kind(global_def_id);
            if !matches!(def_kind, DefKind::Fn | DefKind::AssocFn) {
                continue;
            }
            if !tcx.is_mir_available(global_def_id) {
                continue;
            }
            let fn_name = tcx.def_path_str(def_id.to_def_id());
            if fn_name.contains("::{closure") {
                continue;
            }
            let body = tcx.optimized_mir(global_def_id);
            for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
                let Some(ref terminator) = bb_data.terminator else { continue };
                if let TerminatorKind::Call { ref args, .. } = terminator.kind {
                    for arg in args {
                        let arg_ty = arg.node.ty(body, tcx);
                        if let rustc_middle::ty::TyKind::Closure(closure_def_id, _) = arg_ty.kind() {
                            let closure_name = tcx.def_path_str(*closure_def_id);
                            closure_call_sites
                                .entry(fn_name.clone())
                                .or_default()
                                .insert(closure_name, bb_idx.as_u32());
                        }
                    }
                }
            }
        }

        for parent_key in &step_keys {
            // Skip keys that are themselves closures.
            if parent_key.contains("::{closure") {
                continue;
            }

            let closure_prefix = format!("{}::{{closure", parent_key);
            let mut merged_any = false;

            // Find all closure entries that belong to this parent.
            let closure_steps: Vec<(String, ProtocolStep)> = step_map
                .iter()
                .filter(|(k, _)| k.starts_with(&closure_prefix))
                .map(|(k, v)| (k.clone(), v.clone()))
                .collect();

            if !closure_steps.is_empty() {
                if let Some(parent_step) = step_map.get_mut(parent_key) {
                    for (closure_name, closure_step) in &closure_steps {
                        if !closure_step.actions.is_empty() {
                            // Fix D: Look up the actual Call site BB for this closure.
                            let call_bb = closure_call_sites
                                .get(parent_key)
                                .and_then(|sites| sites.get(closure_name).copied())
                                .unwrap_or(999999);
                            if call_bb != 999999 {
                                eprintln!(
                                    "chronicle-driver: merging closure `{closure_name}` ({} actions) into `{parent_key}` at bb:{call_bb}",
                                    closure_step.actions.len(),
                                );
                            } else {
                                eprintln!(
                                    "chronicle-driver: merging closure `{closure_name}` ({} actions) into `{parent_key}` (no call site found, using bb:999999)",
                                    closure_step.actions.len(),
                                );
                            }
                            parent_step.actions.push(
                                analysis::concurrent_ops::StepAction::InlinedCall {
                                    callee_name: closure_step.function_name.clone(),
                                    callee_actions: closure_step.actions.clone(),
                                    bb: call_bb,
                                },
                            );
                            merged_any = true;
                        }
                        closures_to_remove.push(closure_name.clone());
                    }
                } else {
                    // Parent doesn't have a step yet. If closures have actions,
                    // promote the first closure's step as the parent's step with
                    // the parent's name.
                    let non_empty: Vec<_> = closure_steps
                        .iter()
                        .filter(|(_, s)| !s.actions.is_empty())
                        .collect();
                    if let Some((closure_name, first_closure)) = non_empty.first() {
                        eprintln!(
                            "chronicle-driver: promoting closure `{closure_name}` ({} actions) as step for `{parent_key}`",
                            first_closure.actions.len(),
                        );
                        let mut promoted = first_closure.clone();
                        promoted.function_name = parent_key.clone();
                        promoted.function_def_id = parent_key.clone();

                        // Merge remaining non-empty closure steps.
                        for (cn, cs) in non_empty.iter().skip(1) {
                            let call_bb = closure_call_sites
                                .get(parent_key)
                                .and_then(|sites| sites.get(cn.as_str()).copied())
                                .unwrap_or(999999);
                            eprintln!(
                                "chronicle-driver: also merging closure `{cn}` ({} actions) into promoted `{parent_key}` at bb:{call_bb}",
                                cs.actions.len(),
                            );
                            promoted.actions.push(
                                analysis::concurrent_ops::StepAction::InlinedCall {
                                    callee_name: cs.function_name.clone(),
                                    callee_actions: cs.actions.clone(),
                                    bb: call_bb,
                                },
                            );
                        }

                        step_map.insert(parent_key.clone(), promoted);
                        merged_any = true;
                    }
                    for (cn, _) in &closure_steps {
                        closures_to_remove.push(cn.clone());
                    }
                }
            }

            if merged_any {
                eprintln!(
                    "chronicle-driver: `{parent_key}` now has {} actions after closure merge",
                    step_map.get(parent_key).map_or(0, |s| s.actions.len()),
                );
            }
        }

        // Also find closures whose parent is NOT in step_keys (parent had no step).
        // These are closures with actions whose parent function had zero atomics.
        let all_keys: Vec<String> = step_map.keys().cloned().collect();
        for key in &all_keys {
            if !key.contains("::{closure") {
                continue;
            }
            if closures_to_remove.contains(key) {
                continue;
            }
            // Find the parent by stripping `::{closure...` suffix.
            if let Some(parent_end) = key.find("::{closure") {
                let parent_name = &key[..parent_end];
                if !step_map.contains_key(parent_name) {
                    // Parent doesn't exist — promote this closure.
                    if let Some(closure_step) = step_map.get(key) {
                        if !closure_step.actions.is_empty() {
                            eprintln!(
                                "chronicle-driver: promoting orphan closure `{key}` ({} actions) as `{parent_name}`",
                                closure_step.actions.len(),
                            );
                            let mut promoted = closure_step.clone();
                            promoted.function_name = parent_name.to_string();
                            promoted.function_def_id = parent_name.to_string();
                            step_map.insert(parent_name.to_string(), promoted);
                        }
                    }
                    closures_to_remove.push(key.clone());
                }
            }
        }

        // Remove merged closure entries.
        for key in &closures_to_remove {
            step_map.remove(key);
        }
        if !closures_to_remove.is_empty() {
            eprintln!(
                "chronicle-driver: removed {} closure entries after merge",
                closures_to_remove.len(),
            );
        }

        // Collect all steps into the model.
        model.concurrent_steps = step_map.into_values().collect();

        // Identify shared variables across protocol steps.
        model.shared_variables =
            analysis::shared_vars::identify_shared_variables(&model.concurrent_steps);

        // Pass 4: Call graph extraction for actors with entry_fn config.
        //
        // Loads the protocol config (from CHRONICLE_PROTOCOL_CONFIG env var) and,
        // for each actor that has an `entry_fn` pattern, resolves the entry point
        // DefId in the current crate and traverses the call graph to build an
        // ActorModel with structured ActorActions.
        //
        // Cross-crate callees (whose MIR is not available) fall back to matching
        // against `concurrent_steps` from passes 1-3 PLUS any prior extraction
        // loaded from CHRONICLE_PRIOR_JSON.
        if let Ok(config_path) = std::env::var("CHRONICLE_PROTOCOL_CONFIG") {
            match crate::protocol_config::load_protocol_config(&config_path) {
                Ok(protocol_config) => {
                    // Load prior extraction steps (cross-crate known_steps) if available.
                    let mut all_known_steps = model.concurrent_steps.clone();
                    if let Ok(prior_path) = std::env::var("CHRONICLE_PRIOR_JSON") {
                        match std::fs::read_to_string(&prior_path) {
                            Ok(content) => {
                                match serde_json::from_str::<crate::model::ExtractedModel>(&content) {
                                    Ok(prior_model) => {
                                        let prior_count = prior_model.concurrent_steps.len();
                                        all_known_steps.extend(prior_model.concurrent_steps);
                                        eprintln!(
                                            "chronicle-driver: pass 4 — loaded {} cross-crate known_steps from `{prior_path}`",
                                            prior_count,
                                        );
                                    }
                                    Err(e) => {
                                        eprintln!(
                                            "chronicle-driver: pass 4 — failed to parse prior JSON `{prior_path}`: {e}",
                                        );
                                    }
                                }
                            }
                            Err(e) => {
                                eprintln!(
                                    "chronicle-driver: pass 4 — failed to read prior JSON `{prior_path}`: {e}",
                                );
                            }
                        }
                    }

                    for protocol in &protocol_config.protocol {
                        for (actor_name, actor_config) in &protocol.actor {
                            if let Some(ref entry_fn_pattern) = actor_config.entry_fn {
                                let candidates = analysis::call_graph::resolve_entry_fn(
                                    tcx,
                                    entry_fn_pattern,
                                );
                                if candidates.is_empty() {
                                    eprintln!(
                                        "chronicle-driver: pass 4 — no entry fn matching `{entry_fn_pattern}` \
                                         for actor `{actor_name}` in crate `{}`",
                                        model.crate_name,
                                    );
                                    continue;
                                }
                                // Use the first match (most specific).
                                let (entry_def_id, entry_fn_name) = &candidates[0];
                                if candidates.len() > 1 {
                                    let all_names: Vec<&str> = candidates.iter()
                                        .map(|(_, n)| n.as_str())
                                        .collect();
                                    eprintln!(
                                        "chronicle-driver: pass 4 — multiple matches for `{entry_fn_pattern}`: \
                                         [{}], using `{entry_fn_name}`",
                                        all_names.join(", "),
                                    );
                                }
                                let max_depth: usize = std::env::var("CHRONICLE_MAX_DEPTH")
                                    .ok()
                                    .and_then(|s| s.parse().ok())
                                    .unwrap_or(10);
                                let actor_model = analysis::call_graph::extract_actor_model(
                                    tcx,
                                    *entry_def_id,
                                    actor_name,
                                    actor_config.is_loop,
                                    &all_known_steps,
                                    max_depth,
                                );
                                model.actor_models.push(actor_model);
                            }
                        }
                    }
                }
                Err(e) => {
                    eprintln!(
                        "chronicle-driver: pass 4 — failed to load protocol config from \
                         `{config_path}`: {e}"
                    );
                }
            }
        }

        eprintln!(
            "chronicle-driver: found {} atomic ops, {} state transitions, {} concurrent steps, \
             {} shared vars, {} actor models",
            model.atomic_ops.len(),
            model.state_transitions.len(),
            model.concurrent_steps.len(),
            model.shared_variables.len(),
            model.actor_models.len(),
        );

        model.emit();

        Compilation::Continue
    }
}
