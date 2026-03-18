//! MIR call graph traversal for actor model extraction.
//!
//! Given a designated entry point function (e.g., `poll_dispatch` for the reactor,
//! `start_worker_pool` for workers), walks the MIR call graph recursively and
//! builds an [`ActorModel`] with structured [`ActorAction`]s.
//!
//! The key challenge is that the chronicle-driver runs as a rustc wrapper and only
//! sees ONE crate at a time. Cross-crate callees (e.g., `ChannelNotifier::notify`
//! defined in the transport crate but called from httpe) have no MIR available.
//! For those, we fall back to `known_steps` — the `ProtocolStep`s extracted from
//! the other crate in a previous driver run.

use rustc_hir::def::DefKind;
use rustc_middle::mir::{BasicBlock, Body, Operand, Rvalue, StatementKind, TerminatorKind};
use rustc_middle::ty::TyCtxt;
use rustc_span::def_id::DefId;
use std::collections::{BTreeSet, HashSet, VecDeque};

use super::concurrent_ops::{ActorAction, ActorModel, DispatchArm, ProtocolStep};

/// Channel operation patterns — callee path substring -> (kind, type_hint).
const CHANNEL_RECV_PATTERNS: &[(&str, &str)] = &[
    ("crossbeam_channel::Receiver::recv", "crossbeam"),
    ("crossbeam_channel::Receiver::try_recv", "crossbeam"),
    ("std::sync::mpsc::Receiver::recv", "mpsc"),
    ("std::sync::mpsc::Receiver::try_recv", "mpsc"),
];

const CHANNEL_SEND_PATTERNS: &[(&str, &str)] = &[
    ("crossbeam_channel::Sender::send", "crossbeam"),
    ("crossbeam_channel::Sender::try_send", "crossbeam"),
    ("std::sync::mpsc::Sender::send", "mpsc"),
];

/// Blocking syscall patterns — callee path substring -> syscall name.
const BLOCKING_SYSCALL_PATTERNS: &[(&str, &str)] = &[
    ("epoll_wait", "epoll_wait"),
    ("io_uring_enter", "io_uring_enter"),
    ("kevent64", "kevent"),
    ("kevent", "kevent"),
    ("ppoll", "ppoll"),
    ("poll", "poll"),
];

// ---------------------------------------------------------------------------
// Abstraction 1: Relevance index
// ---------------------------------------------------------------------------

/// Build a set of function names that transitively contain atomic operations
/// or channel operations. Functions NOT in this set are pure computation and
/// can be pruned during call graph traversal.
///
/// This also builds a transitive closure over cross-crate known_steps: any
/// function that calls a function with atomics is itself relevant.
fn build_relevant_functions(
    tcx: TyCtxt<'_>,
    known_steps: &[ProtocolStep],
    step_index: &HashSet<&str>,
) -> BTreeSet<String> {
    let mut relevant: BTreeSet<String> = BTreeSet::new();

    // All functions that directly contain atomics are relevant.
    for step in known_steps {
        relevant.insert(step.function_name.clone());
    }

    // Walk all MIR-available functions and mark those that transitively call
    // a relevant function or contain channel/syscall ops.
    //
    // Because the full transitive closure is expensive, we use a simpler
    // approach: a function is relevant if its MIR body directly calls:
    //   - a function in known_steps (atomic)
    //   - a channel recv/send pattern
    //   - a blocking syscall pattern
    //
    // The call graph traversal will then skip irrelevant callees, giving us
    // the pruning benefit without needing full transitive closure.
    for &def_id in tcx.mir_keys(()) {
        let global_def_id = def_id.to_def_id();
        let def_kind = tcx.def_kind(global_def_id);
        if !matches!(def_kind, DefKind::Fn | DefKind::AssocFn | DefKind::Closure) {
            continue;
        }

        if !tcx.is_mir_available(global_def_id) {
            continue;
        }

        let fn_name = tcx.def_path_str(global_def_id);
        if relevant.contains(&fn_name) {
            continue; // Already known relevant.
        }

        let body = tcx.optimized_mir(global_def_id);
        let mut is_relevant = false;

        'outer: for bb_data in body.basic_blocks.iter() {
            let Some(ref terminator) = bb_data.terminator else {
                continue;
            };
            if let TerminatorKind::Call { ref func, .. } = terminator.kind {
                let ty = func.ty(body, tcx);
                if let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() {
                    let callee_path = tcx.def_path_str(*callee_did);
                    let stripped = strip_generics(&callee_path);
                    let match_path = if stripped != callee_path {
                        stripped.as_str()
                    } else {
                        callee_path.as_str()
                    };

                    // Check channel recv patterns.
                    for &(pattern, _) in CHANNEL_RECV_PATTERNS {
                        if match_path.contains(pattern) {
                            is_relevant = true;
                            break 'outer;
                        }
                    }
                    // Check channel send patterns.
                    for &(pattern, _) in CHANNEL_SEND_PATTERNS {
                        if match_path.contains(pattern) {
                            is_relevant = true;
                            break 'outer;
                        }
                    }
                    // Check blocking syscall patterns.
                    for &(pattern, _) in BLOCKING_SYSCALL_PATTERNS {
                        if match_path.contains(pattern) {
                            is_relevant = true;
                            break 'outer;
                        }
                    }
                    // Check if callee has known atomic step.
                    if find_matching_step(&callee_path, known_steps, step_index).is_some() {
                        is_relevant = true;
                        break 'outer;
                    }
                }
            }
        }

        if is_relevant {
            relevant.insert(fn_name);
        }
    }

    relevant
}

// ---------------------------------------------------------------------------
// Abstraction 2: Drain loop detection
// ---------------------------------------------------------------------------

/// Detect if a MIR body contains a drain loop pattern: a back-edge to a
/// block that starts with a try_recv call.
///
/// Returns a `DrainLoopInfo` describing the collapsed loop if found.
struct DrainLoopInfo {
    /// Actions from one iteration of the loop body (atomics and channel ops).
    body_actions: Vec<ActorAction>,
    /// Channel type of the recv.
    channel_type: String,
}

/// Analyze a function body for drain loop patterns.
///
/// A drain loop is:
///   bb_header: Call(try_recv) -> bb_check
///   bb_check: SwitchInt(Ok/Err) -> [Ok: bb_body, Err: bb_exit]
///   bb_body: ... process ... goto bb_header (back-edge)
///
/// When detected, returns a collapsed representation: one ChannelRecv +
/// the body's interesting actions (emitted once, representing one iteration).
fn detect_drain_loop<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    _this_def_id: DefId,
    known_steps: &[ProtocolStep],
    step_index: &HashSet<&str>,
    relevant_fns: &BTreeSet<String>,
    source_map: &rustc_span::source_map::SourceMap,
    max_depth: usize,
    reachable_fns: &mut Vec<String>,
    call_path: &mut HashSet<DefId>,
) -> Option<DrainLoopInfo> {
    // Look for the pattern: a basic block that starts with a try_recv call
    // AND has a back-edge from some later block.

    // First pass: find all try_recv calls and their target blocks.
    let mut recv_bbs: Vec<(BasicBlock, String)> = Vec::new(); // (bb, channel_type)

    for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };
        if let TerminatorKind::Call { ref func, .. } = terminator.kind {
            let ty = func.ty(body, tcx);
            if let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() {
                let callee_path = tcx.def_path_str(*callee_did);
                let stripped = strip_generics(&callee_path);
                let match_path = if stripped != callee_path {
                    stripped.as_str()
                } else {
                    callee_path.as_str()
                };

                for &(pattern, channel_type) in CHANNEL_RECV_PATTERNS {
                    if match_path.contains(pattern) && match_path.contains("try_recv") {
                        recv_bbs.push((bb_idx, channel_type.to_string()));
                    }
                }
            }
        }
    }

    if recv_bbs.is_empty() {
        return None;
    }

    // Second pass: detect back-edges. A back-edge exists when a block's
    // successor is a block with a lower index (in BFS order) that we've
    // already seen — specifically, the recv header block.
    for (recv_bb, channel_type) in &recv_bbs {
        let mut has_back_edge = false;

        // Walk all blocks looking for a goto/call that targets recv_bb.
        for (_bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
            let Some(ref terminator) = bb_data.terminator else {
                continue;
            };
            for succ in terminator.successors() {
                if succ == *recv_bb && _bb_idx != *recv_bb {
                    // Check if this is a back-edge (the successor comes before us in BFS).
                    // Simple heuristic: if succ.index() <= _bb_idx.index(), it's a back-edge.
                    if recv_bb.as_u32() < _bb_idx.as_u32() {
                        has_back_edge = true;
                    }
                }
            }
        }

        if !has_back_edge {
            continue;
        }

        // We found a drain loop. Extract the body actions (everything between
        // the recv's target and the back-edge source).
        // For simplicity, traverse the loop body and collect interesting actions.
        let mut loop_body_actions: Vec<ActorAction> = Vec::new();

        // Walk blocks dominated by the recv target (the Ok-branch of the SwitchInt
        // after the recv). We approximate this by traversing all blocks from
        // recv_bb+1 to the back-edge source.
        let mut loop_visited: HashSet<BasicBlock> = HashSet::new();
        let mut loop_queue: VecDeque<BasicBlock> = VecDeque::new();

        // Find the SwitchInt after the recv call's target.
        let recv_data = &body.basic_blocks[*recv_bb];
        if let Some(ref term) = recv_data.terminator {
            if let TerminatorKind::Call { target: Some(target_bb), .. } = term.kind {
                loop_queue.push_back(target_bb);
            }
        }

        let mut budget = 128u32;
        while let Some(bb) = loop_queue.pop_front() {
            if budget == 0 || !loop_visited.insert(bb) {
                continue;
            }
            budget -= 1;

            // Don't recurse back past the recv header.
            if bb == *recv_bb {
                continue;
            }

            let bb_data = &body.basic_blocks[bb];
            let Some(ref terminator) = bb_data.terminator else {
                continue;
            };

            let span_str = source_map.span_to_diagnostic_string(terminator.source_info.span);

            if let TerminatorKind::Call { ref func, ref target, .. } = terminator.kind {
                let ty = func.ty(body, tcx);
                if let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() {
                    let callee_path = tcx.def_path_str(*callee_did);
                    if let Some(action) = classify_call(
                        tcx,
                        *callee_did,
                        &callee_path,
                        &span_str,
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth.saturating_sub(1),
                        reachable_fns,
                        call_path,
                    ) {
                        loop_body_actions.push(action);
                    }
                }
                if let &Some(target_bb) = target {
                    loop_queue.push_back(target_bb);
                }
            } else {
                for succ in terminator.successors() {
                    loop_queue.push_back(succ);
                }
            }
        }

        return Some(DrainLoopInfo {
            body_actions: loop_body_actions,
            channel_type: channel_type.clone(),
        });
    }

    None
}

/// Extract an actor model by traversing the call graph from an entry point.
///
/// Parameters:
/// - `tcx`: the type context
/// - `entry_def_id`: the DefId of the entry point function
/// - `actor_name`: name for this actor
/// - `is_loop`: whether the entry function body is a loop
/// - `known_steps`: the already-extracted ProtocolSteps (from pass 1+2+3)
/// - `max_depth`: recursion limit (suggest 10)
///
/// Returns an `ActorModel` with the call graph expanded into `ActorAction`s.
pub fn extract_actor_model(
    tcx: TyCtxt<'_>,
    entry_def_id: DefId,
    actor_name: &str,
    is_loop: bool,
    known_steps: &[ProtocolStep],
    max_depth: usize,
) -> ActorModel {
    let source_map = tcx.sess.source_map();
    let entry_fn_name = tcx.def_path_str(entry_def_id);

    eprintln!(
        "chronicle-driver: call_graph pass 4 — extracting actor `{actor_name}` from `{entry_fn_name}` (max_depth={max_depth})"
    );

    // Build a lookup from function name to ProtocolStep for fast matching.
    let step_index: HashSet<&str> = known_steps.iter().map(|s| s.function_name.as_str()).collect();

    // Abstraction 1: Build relevance index — functions that transitively
    // contain atomics, channel ops, or syscalls.
    let relevant_fns_set = build_relevant_functions(tcx, known_steps, &step_index);
    eprintln!(
        "chronicle-driver: call_graph — relevance index: {} of {} MIR functions are protocol-relevant",
        relevant_fns_set.len(),
        tcx.mir_keys(()).len(),
    );

    let mut reachable_fns: Vec<String> = Vec::new();
    let mut call_path: HashSet<DefId> = HashSet::new();

    let loop_body = if tcx.is_mir_available(entry_def_id) {
        let body = tcx.optimized_mir(entry_def_id);
        reachable_fns.push(entry_fn_name.clone());
        call_path.insert(entry_def_id);
        traverse_body(
            tcx,
            body,
            entry_def_id,
            known_steps,
            &step_index,
            &relevant_fns_set,
            &source_map,
            max_depth,
            &mut reachable_fns,
            &mut call_path,
        )
    } else {
        eprintln!(
            "chronicle-driver: call_graph — MIR not available for `{entry_fn_name}` (cross-crate?)"
        );
        Vec::new()
    };

    eprintln!(
        "chronicle-driver: call_graph — actor `{actor_name}`: {} actions, {} reachable fns",
        loop_body.len(),
        reachable_fns.len(),
    );

    ActorModel {
        name: actor_name.to_string(),
        entry_fn: entry_fn_name,
        is_loop,
        loop_body,
        reachable_fns,
    }
}

/// Traverse a MIR body in BFS/CFG order, extracting `ActorAction`s.
///
/// For each basic block, inspects the terminator:
/// - `Call` -> classify as channel op, syscall, atomic step, or recurse
/// - `SwitchInt` -> emit `Dispatch` or `Conditional` depending on discriminant
///
/// Back-edges (loop headers) are detected via the visited set and skipped.
fn traverse_body<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    _this_def_id: DefId,
    known_steps: &[ProtocolStep],
    step_index: &HashSet<&str>,
    relevant_fns: &BTreeSet<String>,
    source_map: &rustc_span::source_map::SourceMap,
    max_depth: usize,
    reachable_fns: &mut Vec<String>,
    call_path: &mut HashSet<DefId>,
) -> Vec<ActorAction> {
    let mut actions: Vec<ActorAction> = Vec::new();
    let mut visited: HashSet<BasicBlock> = HashSet::new();
    let mut queue: VecDeque<BasicBlock> = VecDeque::new();

    let start = BasicBlock::from_u32(0);
    queue.push_back(start);

    while let Some(bb) = queue.pop_front() {
        if !visited.insert(bb) {
            // Already visited — this is either a join point or a back-edge (loop).
            // Either way, don't re-process.
            continue;
        }

        let bb_data = &body.basic_blocks[bb];
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };

        let span_str = source_map.span_to_diagnostic_string(terminator.source_info.span);

        match &terminator.kind {
            TerminatorKind::Call {
                func,
                target,
                ..
            } => {
                let ty = func.ty(body, tcx);
                if let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() {
                    let callee_path = tcx.def_path_str(*callee_did);

                    if let Some(action) = classify_call(
                        tcx,
                        *callee_did,
                        &callee_path,
                        &span_str,
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth,
                        reachable_fns,
                        call_path,
                    ) {
                        actions.push(action);
                    }
                }

                // Follow the normal return edge.
                if let Some(target_bb) = target {
                    queue.push_back(*target_bb);
                }
            }
            TerminatorKind::SwitchInt {
                discr,
                targets,
            } => {
                let discriminant_desc = describe_switch_discriminant(body, discr);
                let target_bbs: Vec<(u128, BasicBlock)> = targets.iter().collect();
                let otherwise = targets.otherwise();

                // Determine if this is a multi-arm dispatch (enum match) or a boolean branch.
                if target_bbs.len() > 1 || is_enum_discriminant(body, discr) {
                    // Multi-arm dispatch.
                    let mut arms = Vec::new();
                    for (val, target_bb) in &target_bbs {
                        let arm_actions = extract_arm_actions(
                            tcx,
                            body,
                            *target_bb,
                            known_steps,
                            step_index,
                            relevant_fns,
                            source_map,
                            max_depth,
                            reachable_fns,
                            call_path,
                            &visited,
                        );
                        arms.push(DispatchArm {
                            label: format!("{val}"),
                            actions: arm_actions,
                        });
                    }
                    // Otherwise arm.
                    let otherwise_actions = extract_arm_actions(
                        tcx,
                        body,
                        otherwise,
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth,
                        reachable_fns,
                        call_path,
                        &visited,
                    );
                    if !otherwise_actions.is_empty() {
                        arms.push(DispatchArm {
                            label: "_".to_string(),
                            actions: otherwise_actions,
                        });
                    }

                    if !arms.is_empty() {
                        actions.push(ActorAction::Dispatch {
                            discriminant: discriminant_desc,
                            arms,
                            span: span_str.clone(),
                        });
                    }

                    // Mark all target BBs as visited so they aren't re-processed
                    // by the outer BFS (they were processed inside extract_arm_actions).
                    for (_, target_bb) in &target_bbs {
                        visited.insert(*target_bb);
                    }
                    visited.insert(otherwise);
                } else {
                    // Boolean branch (single value target + otherwise).
                    let then_actions = extract_arm_actions(
                        tcx,
                        body,
                        target_bbs.first().map_or(otherwise, |&(_, bb)| bb),
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth,
                        reachable_fns,
                        call_path,
                        &visited,
                    );
                    let else_actions = if !target_bbs.is_empty() {
                        extract_arm_actions(
                            tcx,
                            body,
                            otherwise,
                            known_steps,
                            step_index,
                            relevant_fns,
                            source_map,
                            max_depth,
                            reachable_fns,
                            call_path,
                            &visited,
                        )
                    } else {
                        Vec::new()
                    };

                    // Only emit if at least one arm has interesting actions.
                    if !then_actions.is_empty() || !else_actions.is_empty() {
                        actions.push(ActorAction::Conditional {
                            condition: discriminant_desc,
                            then_actions,
                            else_actions,
                            span: span_str.clone(),
                        });
                    }

                    // Mark targets as visited.
                    for (_, target_bb) in &target_bbs {
                        visited.insert(*target_bb);
                    }
                    visited.insert(otherwise);
                }
            }
            // For Goto, Drop, Assert, etc. — just follow successors.
            _ => {
                for succ in terminator.successors() {
                    queue.push_back(succ);
                }
            }
        }
    }

    actions
}

/// Classify a function call into an `ActorAction`.
///
/// Returns `Some(action)` if the call is interesting (channel op, syscall,
/// atomic step, or recursible callee). Returns `None` for uninteresting calls.
///
/// Abstraction 1: if the callee is not in the `relevant_fns` set and does not
/// match any channel/syscall/atomic pattern, it is pure computation and is
/// skipped entirely (no recursion, no PlainCall emission).
fn classify_call<'tcx>(
    tcx: TyCtxt<'tcx>,
    callee_did: DefId,
    callee_path: &str,
    span_str: &str,
    known_steps: &[ProtocolStep],
    step_index: &HashSet<&str>,
    relevant_fns: &BTreeSet<String>,
    source_map: &rustc_span::source_map::SourceMap,
    max_depth: usize,
    reachable_fns: &mut Vec<String>,
    call_path: &mut HashSet<DefId>,
) -> Option<ActorAction> {
    // Strip generic parameters so that patterns like
    // `crossbeam_channel::Receiver::recv` match the MIR callee path
    // `crossbeam_channel::Receiver::<T>::recv`.
    let stripped_path = strip_generics(callee_path);
    let match_path = if stripped_path != callee_path {
        stripped_path.as_str()
    } else {
        callee_path
    };

    // 1. Check for channel recv operations.
    for &(pattern, channel_type) in CHANNEL_RECV_PATTERNS {
        if match_path.contains(pattern) {
            let blocking = !match_path.contains("try_recv");
            return Some(ActorAction::ChannelRecv {
                channel_type: channel_type.to_string(),
                blocking,
                span: span_str.to_string(),
            });
        }
    }

    // 2. Check for channel send operations.
    for &(pattern, channel_type) in CHANNEL_SEND_PATTERNS {
        if match_path.contains(pattern) {
            return Some(ActorAction::ChannelSend {
                channel_type: channel_type.to_string(),
                span: span_str.to_string(),
            });
        }
    }

    // 3. Check for blocking syscalls.
    for &(pattern, syscall) in BLOCKING_SYSCALL_PATTERNS {
        if match_path.contains(pattern) {
            return Some(ActorAction::BlockingSyscall {
                syscall: syscall.to_string(),
                span: span_str.to_string(),
            });
        }
    }

    // 4. Check if the callee has a known ProtocolStep (contains atomics).
    if let Some(step) = find_matching_step(callee_path, known_steps, step_index) {
        return Some(ActorAction::AtomicStep {
            function_name: callee_path.to_string(),
            actions: step.actions.clone(),
            span: span_str.to_string(),
        });
    }

    // 5. Abstraction 1: Irrelevant subtree pruning.
    //    Before recursing into the callee, check if it (or its transitive
    //    callees) contains any protocol-relevant operations. If not, skip it
    //    entirely — no recursion, no PlainCall, no action emitted.
    if max_depth > 0 && !call_path.contains(&callee_did) && tcx.is_mir_available(callee_did) {
        let def_kind = tcx.def_kind(callee_did);
        if matches!(def_kind, DefKind::Fn | DefKind::AssocFn | DefKind::Closure) {
            // Check relevance: skip irrelevant functions (pure computation).
            let is_relevant = relevant_fns.contains(callee_path)
                || relevant_fns.contains(stripped_path.as_str());

            if !is_relevant {
                // This function's entire transitive call graph contains no
                // atomics, channel ops, or syscalls. Skip it.
                return None;
            }

            let body = tcx.optimized_mir(callee_did);

            // Abstraction 2: Drain loop detection.
            // Before full traversal, check if this function is a drain loop
            // (try_recv in a loop with back-edge). If so, collapse it.
            if let Some(drain_info) = detect_drain_loop(
                tcx, body, callee_did, known_steps, step_index, relevant_fns,
                source_map, max_depth - 1, reachable_fns, call_path,
            ) {
                reachable_fns.push(callee_path.to_string());

                // Emit: one ChannelRecv (non-blocking) + the body's interesting
                // actions, representing "drain 0..N items" collapsed to one iteration.
                let mut collapsed = vec![ActorAction::ChannelRecv {
                    channel_type: drain_info.channel_type,
                    blocking: false,
                    span: span_str.to_string(),
                }];
                collapsed.extend(drain_info.body_actions);

                if collapsed.len() == 1 {
                    return Some(collapsed.into_iter().next().unwrap());
                }
                return Some(ActorAction::Dispatch {
                    discriminant: format!("drain_loop:{callee_path}"),
                    arms: vec![DispatchArm {
                        label: "drain".to_string(),
                        actions: collapsed,
                    }],
                    span: span_str.to_string(),
                });
            }

            reachable_fns.push(callee_path.to_string());
            call_path.insert(callee_did);

            let sub_actions = traverse_body(
                tcx,
                body,
                callee_did,
                known_steps,
                step_index,
                relevant_fns,
                source_map,
                max_depth - 1,
                reachable_fns,
                call_path,
            );

            call_path.remove(&callee_did);

            if !sub_actions.is_empty() {
                // If the callee has exactly one action, flatten it (don't wrap in PlainCall).
                if sub_actions.len() == 1 {
                    return Some(sub_actions.into_iter().next().unwrap());
                }
                return Some(ActorAction::Dispatch {
                    discriminant: format!("call:{callee_path}"),
                    arms: vec![DispatchArm {
                        label: callee_path.to_string(),
                        actions: sub_actions,
                    }],
                    span: span_str.to_string(),
                });
            }
        }
    }

    None
}

/// Look up a callee in the known ProtocolStep list.
///
/// Uses exact match first, then suffix match (the callee path from MIR may
/// include generic parameters that the step's function_name doesn't).
fn find_matching_step<'a>(
    callee_path: &str,
    known_steps: &'a [ProtocolStep],
    step_index: &HashSet<&str>,
) -> Option<&'a ProtocolStep> {
    // Fast path: exact match.
    if step_index.contains(callee_path) {
        return known_steps
            .iter()
            .find(|s| s.function_name == callee_path);
    }

    // Strip generics from callee path for fuzzy match.
    // E.g. "Foo::<Bar>::method" -> "Foo::method"
    let stripped = strip_generics(callee_path);
    if stripped != callee_path {
        if step_index.contains(stripped.as_str()) {
            return known_steps
                .iter()
                .find(|s| s.function_name == stripped);
        }
    }

    // Suffix match: check if any known step's function_name is a suffix of callee_path
    // or vice versa. This handles cases like "module::Type::method" matching "Type::method".
    for step in known_steps {
        if callee_path.ends_with(&step.function_name)
            || step.function_name.ends_with(callee_path)
        {
            return Some(step);
        }
        // Also try with the last two segments (Type::method).
        let callee_suffix = last_n_segments(callee_path, 2);
        let step_suffix = last_n_segments(&step.function_name, 2);
        if !callee_suffix.is_empty() && callee_suffix == step_suffix {
            return Some(step);
        }
    }

    None
}

/// Strip generic parameters from a path: `Foo::<Bar>::method` -> `Foo::method`.
fn strip_generics(path: &str) -> String {
    let mut result = String::with_capacity(path.len());
    let mut depth = 0usize;
    for ch in path.chars() {
        match ch {
            '<' => depth += 1,
            '>' => {
                if depth > 0 {
                    depth -= 1;
                }
            }
            _ if depth == 0 => result.push(ch),
            _ => {}
        }
    }
    // Collapse runs of `::::` left behind when generics sit between path
    // separators (e.g. `Receiver::<T>::recv` -> `Receiver::::recv`).
    while result.contains("::::") {
        result = result.replace("::::", "::");
    }
    result
}

/// Get the last N `::` separated segments of a path.
fn last_n_segments(path: &str, n: usize) -> &str {
    let mut count = 0;
    let mut pos = path.len();
    for (i, _) in path.rmatch_indices("::") {
        count += 1;
        if count == n {
            pos = i;
            break;
        }
    }
    if count >= n {
        &path[pos..]
    } else {
        path
    }
}

/// Maximum nesting depth for intra-function SwitchInt recursion.
/// Prevents stack overflow on extremely large functions (e.g., 5000+ line
/// HttpConnectionHandler methods with 15+ levels of nested match arms).
const MAX_ARM_NEST_DEPTH: usize = 8;

/// Extract actions from a single dispatch/branch arm.
///
/// Follows the CFG from `start_bb` until we reach a block that's already
/// visited or a block that merges back to the main flow. Uses a bounded
/// BFS to avoid traversing the entire rest of the function.
fn extract_arm_actions<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    start_bb: BasicBlock,
    known_steps: &[ProtocolStep],
    step_index: &HashSet<&str>,
    relevant_fns: &BTreeSet<String>,
    source_map: &rustc_span::source_map::SourceMap,
    max_depth: usize,
    reachable_fns: &mut Vec<String>,
    call_path: &mut HashSet<DefId>,
    parent_visited: &HashSet<BasicBlock>,
) -> Vec<ActorAction> {
    extract_arm_actions_inner(
        tcx, body, start_bb, known_steps, step_index, relevant_fns, source_map,
        max_depth, reachable_fns, call_path, parent_visited, MAX_ARM_NEST_DEPTH,
    )
}

fn extract_arm_actions_inner<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    start_bb: BasicBlock,
    known_steps: &[ProtocolStep],
    step_index: &HashSet<&str>,
    relevant_fns: &BTreeSet<String>,
    source_map: &rustc_span::source_map::SourceMap,
    max_depth: usize,
    reachable_fns: &mut Vec<String>,
    call_path: &mut HashSet<DefId>,
    parent_visited: &HashSet<BasicBlock>,
    nest_depth: usize,
) -> Vec<ActorAction> {
    if nest_depth == 0 {
        return Vec::new();
    }

    let mut actions = Vec::new();
    let mut visited: HashSet<BasicBlock> = HashSet::new();
    let mut queue: VecDeque<BasicBlock> = VecDeque::new();
    queue.push_back(start_bb);

    // Bound: arms shouldn't be huge. 64 BBs per arm is generous.
    let mut budget = 64u32;

    while let Some(bb) = queue.pop_front() {
        if budget == 0 {
            break;
        }
        budget -= 1;

        if !visited.insert(bb) {
            continue;
        }
        // If this block was already visited by the parent traversal, stop —
        // we've reached a join point (post-dominator of the switch).
        if parent_visited.contains(&bb) && bb != start_bb {
            continue;
        }

        let bb_data = &body.basic_blocks[bb];
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };

        let span_str = source_map.span_to_diagnostic_string(terminator.source_info.span);

        match &terminator.kind {
            TerminatorKind::Call {
                func,
                target,
                ..
            } => {
                let ty = func.ty(body, tcx);
                if let rustc_middle::ty::TyKind::FnDef(callee_did, _) = ty.kind() {
                    let callee_path = tcx.def_path_str(*callee_did);
                    if let Some(action) = classify_call(
                        tcx,
                        *callee_did,
                        &callee_path,
                        &span_str,
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth,
                        reachable_fns,
                        call_path,
                    ) {
                        actions.push(action);
                    }
                }
                if let Some(target_bb) = target {
                    queue.push_back(*target_bb);
                }
            }
            TerminatorKind::SwitchInt {
                discr,
                targets,
            } => {
                // Nested switch inside an arm — recurse.
                let discriminant_desc = describe_switch_discriminant(body, discr);
                let target_bbs: Vec<(u128, BasicBlock)> = targets.iter().collect();
                let otherwise = targets.otherwise();

                if target_bbs.len() > 1 || is_enum_discriminant(body, discr) {
                    let mut arms = Vec::new();
                    for (val, target_bb) in &target_bbs {
                        let arm_actions = extract_arm_actions_inner(
                            tcx,
                            body,
                            *target_bb,
                            known_steps,
                            step_index,
                            relevant_fns,
                            source_map,
                            max_depth.saturating_sub(1),
                            reachable_fns,
                            call_path,
                            &visited,
                            nest_depth - 1,
                        );
                        arms.push(DispatchArm {
                            label: format!("{val}"),
                            actions: arm_actions,
                        });
                    }
                    let otherwise_actions = extract_arm_actions_inner(
                        tcx,
                        body,
                        otherwise,
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth.saturating_sub(1),
                        reachable_fns,
                        call_path,
                        &visited,
                        nest_depth - 1,
                    );
                    if !otherwise_actions.is_empty() {
                        arms.push(DispatchArm {
                            label: "_".to_string(),
                            actions: otherwise_actions,
                        });
                    }
                    if !arms.is_empty() {
                        actions.push(ActorAction::Dispatch {
                            discriminant: discriminant_desc,
                            arms,
                            span: span_str.clone(),
                        });
                    }
                    for (_, target_bb) in &target_bbs {
                        visited.insert(*target_bb);
                    }
                    visited.insert(otherwise);
                } else {
                    let then_bb = target_bbs.first().map_or(otherwise, |&(_, bb)| bb);
                    let then_actions = extract_arm_actions_inner(
                        tcx,
                        body,
                        then_bb,
                        known_steps,
                        step_index,
                        relevant_fns,
                        source_map,
                        max_depth.saturating_sub(1),
                        reachable_fns,
                        call_path,
                        &visited,
                        nest_depth - 1,
                    );
                    let else_actions = if !target_bbs.is_empty() {
                        extract_arm_actions_inner(
                            tcx,
                            body,
                            otherwise,
                            known_steps,
                            step_index,
                            relevant_fns,
                            source_map,
                            max_depth.saturating_sub(1),
                            reachable_fns,
                            call_path,
                            &visited,
                            nest_depth - 1,
                        )
                    } else {
                        Vec::new()
                    };
                    if !then_actions.is_empty() || !else_actions.is_empty() {
                        actions.push(ActorAction::Conditional {
                            condition: discriminant_desc,
                            then_actions,
                            else_actions,
                            span: span_str.clone(),
                        });
                    }
                    for (_, target_bb) in &target_bbs {
                        visited.insert(*target_bb);
                    }
                    visited.insert(otherwise);
                }
            }
            _ => {
                for succ in terminator.successors() {
                    queue.push_back(succ);
                }
            }
        }
    }

    actions
}

/// Describe the discriminant of a SwitchInt for human-readable output.
///
/// Traces through assignments to find a meaningful name (local variable,
/// field projection, or enum discriminant read).
fn describe_switch_discriminant(body: &Body<'_>, discr: &Operand<'_>) -> String {
    let local = match discr {
        Operand::Copy(place) | Operand::Move(place) => place.local,
        Operand::Constant(c) => return format!("const:{:?}", c.const_),
        _ => return format!("unknown_discr"),
    };

    // Try to find what this local was assigned from.
    for bb_data in body.basic_blocks.iter() {
        for stmt in &bb_data.statements {
            if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                if lhs.local == local && lhs.projection.is_empty() {
                    match rval {
                        Rvalue::Discriminant(place) => {
                            // This is a match on an enum discriminant.
                            let place_str = format!("{place:?}");
                            return format!("discriminant({place_str})");
                        }
                        Rvalue::Use(Operand::Copy(src) | Operand::Move(src)) => {
                            return format!("{src:?}");
                        }
                        _ => {}
                    }
                }
            }
        }
    }

    format!("_{}", local.as_u32())
}

/// Check if a SwitchInt discriminant comes from a `Rvalue::Discriminant` read.
///
/// This distinguishes enum match dispatches from boolean/integer branches.
fn is_enum_discriminant(body: &Body<'_>, discr: &Operand<'_>) -> bool {
    let local = match discr {
        Operand::Copy(place) | Operand::Move(place) => place.local,
        _ => return false,
    };

    for bb_data in body.basic_blocks.iter() {
        for stmt in &bb_data.statements {
            if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                if lhs.local == local && lhs.projection.is_empty() {
                    if matches!(rval, Rvalue::Discriminant(_)) {
                        return true;
                    }
                    // Trace one level: if assigned from another local, check that local.
                    if let Rvalue::Use(Operand::Copy(src) | Operand::Move(src)) = rval {
                        return is_enum_discriminant_local(body, src.local);
                    }
                }
            }
        }
    }

    false
}

/// Recursive helper: check if a local derives from a Discriminant rvalue.
fn is_enum_discriminant_local(body: &Body<'_>, local: rustc_middle::mir::Local) -> bool {
    for bb_data in body.basic_blocks.iter() {
        for stmt in &bb_data.statements {
            if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                if lhs.local == local && lhs.projection.is_empty() {
                    if matches!(rval, Rvalue::Discriminant(_)) {
                        return true;
                    }
                }
            }
        }
    }
    false
}

/// Find all local DefIds whose def_path_str matches a given pattern (substring).
///
/// Used to resolve `entry_fn` patterns from the protocol config to actual DefIds.
pub fn resolve_entry_fn(tcx: TyCtxt<'_>, pattern: &str) -> Vec<(DefId, String)> {
    let mut matches = Vec::new();
    for &def_id in tcx.mir_keys(()) {
        let global_def_id = def_id.to_def_id();
        let def_kind = tcx.def_kind(global_def_id);
        // Include closures so that promoted closure entry points (e.g.
        // `start_worker_pool::{closure#0}`) can be resolved. Pass 3
        // promotes these as concurrent steps with their closure name.
        if !matches!(def_kind, DefKind::Fn | DefKind::AssocFn | DefKind::Closure) {
            continue;
        }
        let fn_name = tcx.def_path_str(global_def_id);
        if fn_name.contains(pattern) {
            matches.push((global_def_id, fn_name));
        }
    }
    matches
}
