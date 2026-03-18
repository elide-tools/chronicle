//! Extract sequenced atomic operations from MIR function bodies.
//!
//! Unlike `atomic_ops.rs` which flattens all atomics into a list,
//! this module preserves:
//! - Intra-function ordering (which atomic happens before which)
//! - Branch conditions between atomics (SwitchInt on atomic return values)
//! - Non-atomic side effects between atomics (channel send, eventfd write)
//!
//! The output is a `ProtocolStep` per function that contains atomics,
//! ready for composition into multi-actor TLA+ specs.

use rustc_data_structures::graph::dominators::Dominators;
use rustc_middle::mir::{
    BasicBlock, Body, Local, Operand, Rvalue, StatementKind, TerminatorKind,
};
use rustc_middle::ty::TyCtxt;
use rustc_span::def_id::LocalDefId;
use std::collections::{BTreeMap, BTreeSet, HashMap, VecDeque};

/// A single protocol step: one function's worth of atomic operations,
/// preserving their sequence and control flow.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
pub struct ProtocolStep {
    /// Fully-qualified function name.
    pub function_name: String,
    /// DefId path for cross-referencing.
    pub function_def_id: String,
    /// Ordered sequence of actions within this function.
    pub actions: Vec<StepAction>,
    /// The `Self` type name if this is a method (for shared var identification).
    pub self_type: Option<String>,
    /// Source file + line for this function.
    pub span: String,
}

/// An action within a protocol step.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
#[serde(tag = "kind")]
pub enum StepAction {
    /// An atomic memory operation.
    AtomicOp {
        /// Place being operated on, e.g. "self.inner.pending"
        place: String,
        /// Atomic type, e.g. "AtomicBool"
        atomic_type: String,
        /// Method name, e.g. "swap", "load", "store"
        method: String,
        /// Memory ordering, e.g. "SeqCst"
        ordering: String,
        /// Second ordering for compare_exchange
        ordering2: Option<String>,
        /// Resolved value argument (e.g. "true", "false", "1")
        value: Option<String>,
        /// Whether this op returns a value that's used later
        has_return: bool,
        /// Label for the return value (used in branch conditions)
        return_label: Option<String>,
        /// Basic block index (for ordering)
        bb: u32,
        /// Source span
        span: String,
    },
    /// A non-atomic side effect (channel send, eventfd write, etc.)
    SideEffect {
        /// Human-readable description
        description: String,
        /// Callee path
        callee: String,
        /// Basic block index
        bb: u32,
        /// Source span
        span: String,
    },
    /// A branch on an atomic operation's return value.
    Branch {
        /// Human-readable condition description
        condition: String,
        /// Which atomic return value is being branched on
        source_label: Option<String>,
        /// Actions taken on the true/matching branch
        true_actions: Vec<StepAction>,
        /// Actions taken on the false/otherwise branch
        false_actions: Vec<StepAction>,
        /// Basic block of the SwitchInt
        bb: u32,
    },
    /// Inlined actions from a callee function.
    InlinedCall {
        /// Name of the inlined function
        callee_name: String,
        /// The callee's actions, spliced inline
        callee_actions: Vec<StepAction>,
        /// BB of the Call terminator
        bb: u32,
    },
}

/// A complete actor model extracted from MIR call graph traversal.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
pub struct ActorModel {
    /// Actor name (from config entry_points section).
    pub name: String,
    /// Entry point function DefId path.
    pub entry_fn: String,
    /// Whether this actor loops (most do — reactor loop, worker recv loop).
    pub is_loop: bool,
    /// The actor's top-level loop body as an ordered action sequence.
    pub loop_body: Vec<ActorAction>,
    /// All functions reachable from this entry point.
    pub reachable_fns: Vec<String>,
}

/// A single action in an actor's loop body, extracted from MIR call graph.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
#[serde(tag = "kind")]
pub enum ActorAction {
    /// Call to a function with known atomic operations.
    AtomicStep {
        function_name: String,
        /// The ProtocolStep's actions, inlined at this call site.
        actions: Vec<StepAction>,
        span: String,
    },
    /// A match/switch dispatch on a discriminant value.
    Dispatch {
        /// What's being matched (e.g., "channel_id", "WorkItem")
        discriminant: String,
        /// Arms: (label, actions)
        arms: Vec<DispatchArm>,
        span: String,
    },
    /// Conditional (if-else) on a runtime value.
    Conditional {
        condition: String,
        then_actions: Vec<ActorAction>,
        else_actions: Vec<ActorAction>,
        span: String,
    },
    /// Channel recv (blocking or try_recv). Defines the wait point.
    ChannelRecv {
        channel_type: String,
        blocking: bool,
        span: String,
    },
    /// Channel send.
    ChannelSend {
        channel_type: String,
        span: String,
    },
    /// A blocking syscall (epoll_wait, io_uring_enter).
    BlockingSyscall {
        syscall: String,
        span: String,
    },
    /// A function call that doesn't contain atomics but is structurally important.
    PlainCall {
        function_name: String,
        span: String,
    },
}

/// One arm of a dispatch (match) action.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
pub struct DispatchArm {
    pub label: String,
    pub actions: Vec<ActorAction>,
}

/// Known side-effect function patterns to detect between atomics.
const SIDE_EFFECT_PATTERNS: &[(&str, &str)] = &[
    ("crossbeam_channel::Sender::send", "channel.send"),
    ("crossbeam_channel::Sender::try_send", "channel.try_send"),
    ("crossbeam_channel::Receiver::recv", "channel.recv"),
    ("crossbeam_channel::Receiver::try_recv", "channel.try_recv"),
    // eventfd/pipe writes (libc::write with fd argument)
    ("libc::write", "fd.write"),
    ("libc::read", "fd.read"),
    // Rust std file writes
    ("std::io::Write::write", "fd.write"),
    // Reactor syscalls
    ("epoll_wait", "epoll_wait"),
    ("io_uring_enter", "io_uring_enter"),
    ("kevent64", "kevent"),
    ("ppoll", "poll"),
];

/// Internal record of an atomic op found in a basic block.
struct AtomicRecord {
    bb: BasicBlock,
    place: String,
    atomic_type: String,
    method: String,
    ordering: String,
    ordering2: Option<String>,
    /// Resolved value argument (e.g. "true", "false", "1")
    value: Option<String>,
    /// The local that receives the return value (for swap, load, CAS, fetch_*)
    return_local: Option<Local>,
    span: String,
}

/// Internal record of a side effect found in a basic block.
struct SideEffectRecord {
    bb: BasicBlock,
    description: String,
    callee: String,
    span: String,
}

/// Internal record of an inlined callee call found in a basic block.
struct InlinedCallRecord {
    bb: BasicBlock,
    callee_name: String,
    callee_actions: Vec<StepAction>,
    #[allow(dead_code)]
    span: String,
}

/// Compute a CFG visit order via BFS from BB0, following terminator successors.
///
/// Returns a map from BasicBlock to its visit order (lower = earlier in execution).
/// This respects actual control flow rather than relying on BB index ordering,
/// which in MIR does NOT correspond to execution order.
fn compute_cfg_order(body: &Body<'_>) -> HashMap<BasicBlock, u32> {
    let mut order: HashMap<BasicBlock, u32> = HashMap::new();
    let mut queue: VecDeque<BasicBlock> = VecDeque::new();
    let mut counter = 0u32;

    let start = BasicBlock::from_u32(0);
    queue.push_back(start);
    order.insert(start, counter);
    counter += 1;

    while let Some(bb) = queue.pop_front() {
        let bb_data = &body.basic_blocks[bb];
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };
        for succ in terminator.successors() {
            if !order.contains_key(&succ) {
                order.insert(succ, counter);
                counter += 1;
                queue.push_back(succ);
            }
        }
    }
    order
}

/// Compute a dominator-tree topological sort order for a set of basic blocks.
///
/// For blocks A and B: if A dominates B, A comes first.
/// If neither dominates the other (parallel branches), use CFG visit order as tiebreaker.
fn dominator_sort_key(
    bb: BasicBlock,
    dominators: &Dominators<BasicBlock>,
    cfg_order: &HashMap<BasicBlock, u32>,
) -> (u32, u32) {
    // Primary key: dominator tree depth (how many dominators above BB0).
    // This ensures that a dominator always sorts before its dominated blocks.
    let mut depth = 0u32;
    let mut current = bb;
    while let Some(idom) = dominators.immediate_dominator(current) {
        if idom == current {
            break; // BB0 dominates itself
        }
        depth += 1;
        current = idom;
    }
    // Secondary key: CFG visit order (for blocks at the same dominator depth).
    let cfg_pos = cfg_order.get(&bb).copied().unwrap_or(u32::MAX);
    (depth, cfg_pos)
}

/// Extract protocol steps from a MIR body.
///
/// Only returns a `ProtocolStep` if the function contains 1+ atomic operations
/// (either directly or via inlined callees).
///
/// When `callee_steps` is `Some`, calls to functions that have a known `ProtocolStep`
/// will be inlined: the callee's actions are spliced into the caller's action sequence
/// at the call site. This lets the reactor model see `pending.load(SeqCst)` inside
/// `poll_dispatch` even though it actually lives in `is_pending()`.
pub fn extract_protocol_step<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    def_id: LocalDefId,
    callee_steps: Option<&HashMap<String, ProtocolStep>>,
) -> Option<ProtocolStep> {
    let source_map = tcx.sess.source_map();
    let fn_name = tcx.def_path_str(def_id.to_def_id());

    // First pass: find all atomic ops, side effects, and inlinable calls in this function.
    let mut atomics: Vec<AtomicRecord> = Vec::new();
    let mut side_effects: Vec<SideEffectRecord> = Vec::new();
    let mut inlined_calls: Vec<InlinedCallRecord> = Vec::new();

    for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };

        let TerminatorKind::Call {
            ref func,
            ref args,
            ref destination,
            ..
        } = terminator.kind
        else {
            continue;
        };

        // Resolve callee.
        let callee_def_id = {
            let ty = func.ty(body, tcx);
            match ty.kind() {
                rustc_middle::ty::TyKind::FnDef(def_id, _) => *def_id,
                _ => continue,
            }
        };

        let callee_path = tcx.def_path_str(callee_def_id);
        let span_str = source_map.span_to_diagnostic_string(terminator.source_info.span);

        // Check if this is an atomic operation.
        if callee_path.contains("::sync::atomic::") {
            if let Some((atomic_type, method)) = parse_atomic_callee(&callee_path) {
                let (ordering, ordering2) =
                    crate::analysis::atomic_ops::extract_orderings(tcx, body, args, &method);

                let place = if !args.is_empty() {
                    crate::analysis::atomic_ops::describe_operand(tcx, body, &args[0].node)
                } else {
                    "unknown".to_string()
                };

                let value = match method.as_str() {
                    "store" | "swap" => {
                        if args.len() > 1 {
                            Some(crate::analysis::atomic_ops::resolve_value(tcx, body, &args[1].node))
                        } else {
                            None
                        }
                    }
                    "compare_exchange" | "compare_exchange_weak" => {
                        if args.len() > 2 {
                            Some(crate::analysis::atomic_ops::resolve_value(tcx, body, &args[2].node))
                        } else {
                            None
                        }
                    }
                    "fetch_add" | "fetch_sub" | "fetch_and" | "fetch_or" | "fetch_xor" => {
                        if args.len() > 1 {
                            Some(crate::analysis::atomic_ops::resolve_value(tcx, body, &args[1].node))
                        } else {
                            None
                        }
                    }
                    _ => None,
                };

                let return_local = Some(destination.local);

                atomics.push(AtomicRecord {
                    bb: bb_idx,
                    place,
                    atomic_type,
                    method,
                    ordering,
                    ordering2,
                    value,
                    return_local,
                    span: span_str,
                });
                continue;
            }
        }

        // Check if this is a call to a function with a known ProtocolStep (callee inlining).
        if let Some(ref callee_map) = callee_steps {
            if let Some(callee_step) = callee_map.get(&callee_path) {
                // Record as an inlined call — the callee's actions will be spliced in.
                // Treat each atomic op in the callee as if it happened at this call site.
                // For the action tree builder, we treat this as a side effect at this BB
                // but the emitter will expand it into the callee's full action sequence.
                inlined_calls.push(InlinedCallRecord {
                    bb: bb_idx,
                    callee_name: callee_path.clone(),
                    callee_actions: callee_step.actions.clone(),
                    span: span_str.clone(),
                });
                continue;
            }
        }

        // Check if this is a known side effect.
        for &(pattern, description) in SIDE_EFFECT_PATTERNS {
            if callee_path.contains(pattern) || callee_path.ends_with(pattern) {
                side_effects.push(SideEffectRecord {
                    bb: bb_idx,
                    description: description.to_string(),
                    callee: callee_path.clone(),
                    span: span_str.clone(),
                });
                break;
            }
        }
    }

    // Only produce a step if there are atomic ops (direct or inlined).
    if atomics.is_empty() && inlined_calls.is_empty() {
        return None;
    }

    // Get dominators and CFG visit order for proper execution ordering.
    let dominators = body.basic_blocks.dominators();
    let cfg_order = compute_cfg_order(body);

    // Sort atomics by dominator-tree topological order, NOT by BB index.
    // BB indices in MIR do NOT correspond to execution order.
    // Dominator depth ensures A comes before B when A dominates B.
    // CFG visit order breaks ties for blocks at the same depth.
    atomics.sort_by_key(|a| dominator_sort_key(a.bb, dominators, &cfg_order));
    side_effects.sort_by_key(|se| dominator_sort_key(se.bb, dominators, &cfg_order));
    inlined_calls.sort_by_key(|ic| dominator_sort_key(ic.bb, dominators, &cfg_order));

    // Build a map from return locals to atomic labels (for branch detection).
    let mut return_local_to_label: HashMap<Local, String> = HashMap::new();
    for (i, atomic) in atomics.iter().enumerate() {
        if let Some(local) = atomic.return_local {
            let label = format!("atomic_{i}_{}", atomic.method);
            return_local_to_label.insert(local, label);
        }
    }

    // Collect SwitchInt terminators that branch on atomic return values.
    let mut atomic_branches: BTreeMap<BasicBlock, AtomicBranch> = BTreeMap::new();
    for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };
        if let TerminatorKind::SwitchInt {
            ref discr,
            ref targets,
        } = terminator.kind
        {
            // Check if the discriminant derives from an atomic return value.
            let local = match discr {
                Operand::Copy(place) | Operand::Move(place) => place.local,
                _ => continue,
            };

            // Check direct match or trace through assignments.
            let source_label = return_local_to_label
                .get(&local)
                .cloned()
                .or_else(|| {
                    // Trace the local back through assignments to find the atomic.
                    trace_to_atomic_return(body, local, &return_local_to_label)
                });

            if let Some(label) = source_label {
                // Collect branch targets.
                let mut value_targets: Vec<(u128, BasicBlock)> = Vec::new();
                for (val, target) in targets.iter() {
                    value_targets.push((val, target));
                }
                let otherwise = targets.otherwise();

                atomic_branches.insert(
                    bb_idx,
                    AtomicBranch {
                        source_label: label,
                        value_targets,
                        otherwise,
                    },
                );
            }
        }
    }

    // Build the action sequence using recursive tree construction.
    let actions = build_action_tree(
        &atomics,
        &side_effects,
        &inlined_calls,
        &atomic_branches,
        dominators,
        &cfg_order,
    );

    // Determine self type.
    let self_type = body.local_decls.get(Local::from_u32(1)).and_then(|decl| {
        let ty = decl.ty;
        let peeled = ty.peel_refs();
        if let rustc_middle::ty::TyKind::Adt(adt_def, _) = peeled.kind() {
            Some(tcx.def_path_str(adt_def.did()))
        } else {
            None
        }
    });

    let fn_span = source_map.span_to_diagnostic_string(body.span);

    Some(ProtocolStep {
        function_name: fn_name.clone(),
        function_def_id: fn_name,
        actions,
        self_type,
        span: fn_span,
    })
}

/// Parse a callee path like `core::sync::atomic::AtomicBool::swap` into (type, method).
fn parse_atomic_callee(path: &str) -> Option<(String, String)> {
    let segments: Vec<&str> = path.split("::").collect();
    if segments.len() < 2 {
        return None;
    }
    let method = segments[segments.len() - 1];
    let type_seg = segments[segments.len() - 2];
    let type_name = type_seg.split('<').next().unwrap_or(type_seg);

    const ATOMIC_TYPES: &[&str] = &[
        "AtomicBool", "AtomicU8", "AtomicU16", "AtomicU32", "AtomicU64",
        "AtomicUsize", "AtomicI8", "AtomicI16", "AtomicI32", "AtomicI64",
        "AtomicIsize", "AtomicPtr",
    ];
    const ATOMIC_METHODS: &[&str] = &[
        "swap", "load", "store", "compare_exchange", "compare_exchange_weak",
        "fetch_add", "fetch_sub", "fetch_and", "fetch_or", "fetch_xor",
    ];

    if ATOMIC_TYPES.contains(&type_name) && ATOMIC_METHODS.contains(&method) {
        Some((type_name.to_string(), method.to_string()))
    } else {
        None
    }
}

/// Trace a local through assignments to find if it derives from an atomic return value.
fn trace_to_atomic_return(
    body: &Body<'_>,
    local: Local,
    return_labels: &HashMap<Local, String>,
) -> Option<String> {
    // Simple single-hop trace: check if local is assigned from another local.
    for bb_data in body.basic_blocks.iter() {
        for stmt in &bb_data.statements {
            if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                if lhs.local == local && lhs.projection.is_empty() {
                    match rval {
                        Rvalue::Use(Operand::Copy(place) | Operand::Move(place)) => {
                            if let Some(label) = return_labels.get(&place.local) {
                                return Some(label.clone());
                            }
                            // One more hop.
                            return trace_to_atomic_return(body, place.local, return_labels);
                        }
                        _ => {}
                    }
                }
            }
        }
    }
    None
}

struct AtomicBranch {
    source_label: String,
    value_targets: Vec<(u128, BasicBlock)>,
    otherwise: BasicBlock,
}

/// Check if `bb` is dominated by any of the given branch target BBs.
/// Returns the target BB that dominates it, if any.
fn dominated_by_branch_target(
    bb: BasicBlock,
    targets: &[(u128, BasicBlock)],
    otherwise: BasicBlock,
    dominators: &Dominators<BasicBlock>,
) -> Option<BranchArm> {
    for &(val, target_bb) in targets {
        if bb == target_bb || dominators.dominates(target_bb, bb) {
            return Some(BranchArm::Value(val, target_bb));
        }
    }
    if bb == otherwise || dominators.dominates(otherwise, bb) {
        return Some(BranchArm::Otherwise(otherwise));
    }
    None
}

#[derive(Debug, Clone, Copy)]
#[allow(dead_code)]
enum BranchArm {
    Value(u128, BasicBlock),
    Otherwise(BasicBlock),
}

/// Build a properly nested action tree from atomics, side effects, and branches.
///
/// The key insight: when a SwitchInt on atomic A's result has targets T1 and T2,
/// any atomic B whose BB is dominated by T1 is INSIDE the T1 branch arm.
/// It should appear in `true_actions`/`false_actions`, not at the top level.
///
/// Algorithm:
/// 1. Walk atomics and side effects in dominator-sorted order.
/// 2. For each atomic, check if a branch on its result exists.
/// 3. If so, partition all SUBSEQUENT atomics/side-effects into:
///    - those dominated by a value target (go into true_actions)
///    - those dominated by the otherwise target (go into false_actions)
///    - those not dominated by any target (remain at top level — they're after the join point)
/// 4. Recurse into each arm to handle nested branches.
fn build_action_tree(
    atomics: &[AtomicRecord],
    side_effects: &[SideEffectRecord],
    inlined_calls: &[InlinedCallRecord],
    branches: &BTreeMap<BasicBlock, AtomicBranch>,
    dominators: &Dominators<BasicBlock>,
    cfg_order: &HashMap<BasicBlock, u32>,
) -> Vec<StepAction> {
    // Build a stable BB -> canonical label map from the top-level sorted atomics.
    // This is used at ALL recursion levels so that nested atomics' labels match
    // the source_label stored in AtomicBranch (which was derived from these same indices).
    let bb_to_label: HashMap<BasicBlock, String> = atomics
        .iter()
        .enumerate()
        .map(|(i, a)| (a.bb, format!("atomic_{i}_{}", a.method)))
        .collect();

    // All indices start in scope.
    let atomic_indices: Vec<usize> = (0..atomics.len()).collect();
    let se_indices: Vec<usize> = (0..side_effects.len()).collect();
    let ic_indices: Vec<usize> = (0..inlined_calls.len()).collect();

    build_action_tree_recursive(
        atomics,
        side_effects,
        inlined_calls,
        branches,
        dominators,
        cfg_order,
        &bb_to_label,
        &atomic_indices,
        &se_indices,
        &ic_indices,
    )
}

/// Unified recursive action-tree builder.
///
/// Operates on subsets of the original `atomics` and `side_effects` arrays,
/// identified by index slices. Uses `bb_to_label` for stable label resolution
/// so that `AtomicBranch.source_label` matching works at every nesting level.
fn build_action_tree_recursive(
    atomics: &[AtomicRecord],
    side_effects: &[SideEffectRecord],
    inlined_calls: &[InlinedCallRecord],
    branches: &BTreeMap<BasicBlock, AtomicBranch>,
    dominators: &Dominators<BasicBlock>,
    cfg_order: &HashMap<BasicBlock, u32>,
    bb_to_label: &HashMap<BasicBlock, String>,
    atomic_indices: &[usize],
    se_indices: &[usize],
    ic_indices: &[usize],
) -> Vec<StepAction> {
    build_action_tree_recursive_inner(
        atomics, side_effects, inlined_calls, branches, dominators, cfg_order,
        bb_to_label, atomic_indices, se_indices, ic_indices, &mut BTreeSet::new(), None,
    )
}

fn build_action_tree_recursive_inner(
    atomics: &[AtomicRecord],
    side_effects: &[SideEffectRecord],
    inlined_calls: &[InlinedCallRecord],
    branches: &BTreeMap<BasicBlock, AtomicBranch>,
    dominators: &Dominators<BasicBlock>,
    cfg_order: &HashMap<BasicBlock, u32>,
    bb_to_label: &HashMap<BasicBlock, String>,
    atomic_indices: &[usize],
    se_indices: &[usize],
    ic_indices: &[usize],
    processed_branches: &mut BTreeSet<BasicBlock>,
    // The entry BB for this arm (if we're inside a branch). Used to detect
    // deferred branches that are at this scope level even when there are no
    // atomics/side-effects in scope.
    scope_entry_bb: Option<BasicBlock>,
) -> Vec<StepAction> {
    let mut actions = Vec::new();
    let mut consumed_atomics: BTreeSet<usize> = BTreeSet::new();
    let mut consumed_ses: BTreeSet<usize> = BTreeSet::new();
    let mut consumed_ics: BTreeSet<usize> = BTreeSet::new();
    let mut ai = 0;

    while ai < atomic_indices.len() {
        let idx = atomic_indices[ai];
        if consumed_atomics.contains(&idx) {
            ai += 1;
            continue;
        }
        let atomic = &atomics[idx];

        let label = bb_to_label
            .get(&atomic.bb)
            .cloned()
            .unwrap_or_else(|| format!("atomic_{idx}_{}", atomic.method));
        let has_return = matches!(
            atomic.method.as_str(),
            "swap" | "load" | "compare_exchange" | "compare_exchange_weak"
                | "fetch_add" | "fetch_sub" | "fetch_and" | "fetch_or" | "fetch_xor"
        );

        // Insert any side effects whose BB is earlier in CFG and dominates this atomic.
        for &si in se_indices.iter() {
            if consumed_ses.contains(&si) {
                continue;
            }
            let se = &side_effects[si];
            let se_order = cfg_order.get(&se.bb).copied().unwrap_or(u32::MAX);
            let atomic_order = cfg_order.get(&atomic.bb).copied().unwrap_or(u32::MAX);
            if se_order < atomic_order && dominators.dominates(se.bb, atomic.bb) {
                actions.push(StepAction::SideEffect {
                    description: se.description.clone(),
                    callee: se.callee.clone(),
                    bb: se.bb.as_u32(),
                    span: se.span.clone(),
                });
                consumed_ses.insert(si);
            }
        }

        // Insert any inlined calls whose BB is earlier in CFG and dominates this atomic.
        for &ici in ic_indices.iter() {
            if consumed_ics.contains(&ici) {
                continue;
            }
            let ic = &inlined_calls[ici];
            let ic_order = cfg_order.get(&ic.bb).copied().unwrap_or(u32::MAX);
            let atomic_order = cfg_order.get(&atomic.bb).copied().unwrap_or(u32::MAX);
            if ic_order < atomic_order && dominators.dominates(ic.bb, atomic.bb) {
                actions.push(StepAction::InlinedCall {
                    callee_name: ic.callee_name.clone(),
                    callee_actions: ic.callee_actions.clone(),
                    bb: ic.bb.as_u32(),
                });
                consumed_ics.insert(ici);
            }
        }

        // Emit the atomic operation.
        consumed_atomics.insert(idx);
        actions.push(StepAction::AtomicOp {
            place: atomic.place.clone(),
            atomic_type: atomic.atomic_type.clone(),
            method: atomic.method.clone(),
            ordering: atomic.ordering.clone(),
            ordering2: atomic.ordering2.clone(),
            value: atomic.value.clone(),
            has_return,
            return_label: if has_return { Some(label.clone()) } else { None },
            bb: atomic.bb.as_u32(),
            span: atomic.span.clone(),
        });

        // Check if there's a branch on this atomic's return value.
        // The branch must be dominated by this atomic's BB (reachable from it)
        // AND not already processed.
        let branch_for_this = branches
            .iter()
            .find(|(bb, br)| {
                if br.source_label != label || processed_branches.contains(bb) {
                    return false;
                }
                if !dominators.dominates(atomic.bb, **bb) {
                    return false;
                }
                // Only match if no OTHER unconsumed atomic's BB is between
                // this atomic and the branch BB. If another atomic intervenes,
                // this branch should be discovered as a deferred branch inside
                // the intervening atomic's branch arm.
                let no_intervening = !atomic_indices[(ai + 1)..].iter().any(|&j| {
                    if consumed_atomics.contains(&j) {
                        return false;
                    }
                    let other_bb = atomics[j].bb;
                    // other is between atomic and branch if:
                    // atomic dominates other AND other dominates branch
                    dominators.dominates(atomic.bb, other_bb)
                        && dominators.dominates(other_bb, **bb)
                });
                no_intervening
            })
            .map(|(&bb, br)| (bb, br));

        if let Some((branch_bb, branch)) = branch_for_this {
            // Partition remaining (unconsumed) atomics and side effects into:
            //   - value arm (dominated by a value target BB)
            //   - otherwise arm (dominated by the otherwise BB)
            //   - after join (not dominated by any branch target — stay at this level)
            let mut value_arm_ai: Vec<usize> = Vec::new();
            let mut otherwise_arm_ai: Vec<usize> = Vec::new();

            for &j in &atomic_indices[(ai + 1)..] {
                if consumed_atomics.contains(&j) {
                    continue;
                }
                if let Some(arm) = dominated_by_branch_target(
                    atomics[j].bb,
                    &branch.value_targets,
                    branch.otherwise,
                    dominators,
                ) {
                    consumed_atomics.insert(j);
                    match arm {
                        BranchArm::Value(_, _) => value_arm_ai.push(j),
                        BranchArm::Otherwise(_) => otherwise_arm_ai.push(j),
                    }
                }
                // else: not dominated by any target — it's after the join point,
                // stays in the outer loop for later processing.
            }

            let mut value_arm_si: Vec<usize> = Vec::new();
            let mut otherwise_arm_si: Vec<usize> = Vec::new();

            for &si in se_indices.iter() {
                if consumed_ses.contains(&si) {
                    continue;
                }
                if let Some(arm) = dominated_by_branch_target(
                    side_effects[si].bb,
                    &branch.value_targets,
                    branch.otherwise,
                    dominators,
                ) {
                    consumed_ses.insert(si);
                    match arm {
                        BranchArm::Value(_, _) => value_arm_si.push(si),
                        BranchArm::Otherwise(_) => otherwise_arm_si.push(si),
                    }
                }
            }

            let mut value_arm_ic: Vec<usize> = Vec::new();
            let mut otherwise_arm_ic: Vec<usize> = Vec::new();

            for &ici in ic_indices.iter() {
                if consumed_ics.contains(&ici) {
                    continue;
                }
                if let Some(arm) = dominated_by_branch_target(
                    inlined_calls[ici].bb,
                    &branch.value_targets,
                    branch.otherwise,
                    dominators,
                ) {
                    consumed_ics.insert(ici);
                    match arm {
                        BranchArm::Value(_, _) => value_arm_ic.push(ici),
                        BranchArm::Otherwise(_) => otherwise_arm_ic.push(ici),
                    }
                }
            }

            // Recurse into each arm. The same bb_to_label and branches maps
            // are passed through, so nested atomic labels resolve correctly.
            processed_branches.insert(branch_bb);
            let value_entry = branch.value_targets.first().map(|(_, bb)| *bb);
            let otherwise_entry = Some(branch.otherwise);
            let true_actions = build_action_tree_recursive_inner(
                atomics,
                side_effects,
                inlined_calls,
                branches,
                dominators,
                cfg_order,
                bb_to_label,
                &value_arm_ai,
                &value_arm_si,
                &value_arm_ic,
                processed_branches,
                value_entry,
            );
            let false_actions = build_action_tree_recursive_inner(
                atomics,
                side_effects,
                inlined_calls,
                branches,
                dominators,
                cfg_order,
                bb_to_label,
                &otherwise_arm_ai,
                &otherwise_arm_si,
                &otherwise_arm_ic,
                processed_branches,
                otherwise_entry,
            );

            let condition = format!(
                "{} == {}",
                label,
                branch
                    .value_targets
                    .iter()
                    .map(|(v, _)| format!("{v}"))
                    .collect::<Vec<_>>()
                    .join("|")
            );

            actions.push(StepAction::Branch {
                condition,
                source_label: Some(label),
                true_actions,
                false_actions,
                bb: branch_bb.as_u32(),
            });
        }

        ai += 1;
    }

    // Check for "deferred branches" — branches on atomic return values where the atomic
    // was consumed at an outer level, but the SwitchInt is inside this scope.
    // Example: swap happens at the top level, but `if !was_pending { write_eventfd }`
    // is nested inside the otherwise arm of a different branch (on load result).
    //
    // We detect these by finding AtomicBranch entries whose BB:
    //   1. Is in the current scope (dominated by some entry in this arm's indices), AND
    //   2. Hasn't been processed yet (its source_label's atomic is already consumed at outer level)
    let scope_bbs: BTreeSet<BasicBlock> = atomic_indices.iter()
        .map(|&i| atomics[i].bb)
        .chain(se_indices.iter().map(|&i| side_effects[i].bb))
        .chain(ic_indices.iter().map(|&i| inlined_calls[i].bb))
        .collect();

    for (&branch_bb, branch) in branches.iter() {
        // Skip branches already processed (at this or any outer level).
        if processed_branches.contains(&branch_bb) {
            continue;
        }

        // Check if this branch BB is reachable from our scope.
        // A branch is in scope if:
        //   - It's dominated by one of our scope BBs (atomics/side-effects/inlined), OR
        //   - It IS the scope entry BB (for arm scopes), OR
        //   - It's dominated by the scope entry BB
        let in_scope = scope_bbs.iter().any(|&sb| dominators.dominates(sb, branch_bb))
            || atomic_indices.iter().any(|&i| {
                let ab = atomics[i].bb;
                dominators.dominates(ab, branch_bb) || ab == branch_bb
            })
            || scope_entry_bb.map_or(false, |entry| {
                branch_bb == entry || dominators.dominates(entry, branch_bb)
            });

        if !in_scope {
            continue;
        }

        // Partition side effects in current scope into this branch's arms.
        let mut value_arm_si: Vec<usize> = Vec::new();
        let mut otherwise_arm_si: Vec<usize> = Vec::new();

        for &si in se_indices.iter() {
            if consumed_ses.contains(&si) {
                continue;
            }
            if let Some(arm) = dominated_by_branch_target(
                side_effects[si].bb,
                &branch.value_targets,
                branch.otherwise,
                dominators,
            ) {
                consumed_ses.insert(si);
                match arm {
                    BranchArm::Value(_, _) => value_arm_si.push(si),
                    BranchArm::Otherwise(_) => otherwise_arm_si.push(si),
                }
            }
        }

        // Partition inlined calls in current scope into this branch's arms.
        let mut value_arm_ic: Vec<usize> = Vec::new();
        let mut otherwise_arm_ic: Vec<usize> = Vec::new();

        for &ici in ic_indices.iter() {
            if consumed_ics.contains(&ici) {
                continue;
            }
            if let Some(arm) = dominated_by_branch_target(
                inlined_calls[ici].bb,
                &branch.value_targets,
                branch.otherwise,
                dominators,
            ) {
                consumed_ics.insert(ici);
                match arm {
                    BranchArm::Value(_, _) => value_arm_ic.push(ici),
                    BranchArm::Otherwise(_) => otherwise_arm_ic.push(ici),
                }
            }
        }

        // Don't skip even if both arms are empty of side-effects —
        // there may be nested deferred branches inside the arms.
        // (The recursive call will handle them.)

        processed_branches.insert(branch_bb);
        let value_entry = branch.value_targets.first().map(|(_, bb)| *bb);
        let otherwise_entry = Some(branch.otherwise);
        let true_actions = build_action_tree_recursive_inner(
            atomics, side_effects, inlined_calls, branches, dominators, cfg_order, bb_to_label,
            &[], &value_arm_si, &value_arm_ic, processed_branches, value_entry,
        );
        let false_actions = build_action_tree_recursive_inner(
            atomics, side_effects, inlined_calls, branches, dominators, cfg_order, bb_to_label,
            &[], &otherwise_arm_si, &otherwise_arm_ic, processed_branches, otherwise_entry,
        );

        let condition = format!(
            "{} == {}",
            branch.source_label,
            branch.value_targets.iter()
                .map(|(v, _)| format!("{v}"))
                .collect::<Vec<_>>()
                .join("|")
        );

        actions.push(StepAction::Branch {
            condition,
            source_label: Some(branch.source_label.clone()),
            true_actions,
            false_actions,
            bb: branch_bb.as_u32(),
        });
    }

    // Add any remaining side effects not yet consumed.
    for &si in se_indices.iter() {
        if consumed_ses.contains(&si) {
            continue;
        }
        let se = &side_effects[si];
        let dominated_by_any = atomic_indices.iter().any(|&idx| {
            dominators.dominates(atomics[idx].bb, se.bb)
        }) || scope_entry_bb.map_or(false, |entry| {
            dominators.dominates(entry, se.bb) || entry == se.bb
        });
        if dominated_by_any {
            actions.push(StepAction::SideEffect {
                description: se.description.clone(),
                callee: se.callee.clone(),
                bb: se.bb.as_u32(),
                span: se.span.clone(),
            });
            consumed_ses.insert(si);
        }
    }

    // Add any remaining inlined calls not yet consumed.
    // If there are no atomics at all, emit all inlined calls unconditionally
    // (they're the only content of this step — e.g., a closure that just calls is_pending).
    let no_atomics = atomic_indices.is_empty();
    for &ici in ic_indices.iter() {
        if consumed_ics.contains(&ici) {
            continue;
        }
        let ic = &inlined_calls[ici];
        let dominated_by_any = no_atomics || atomic_indices.iter().any(|&idx| {
            dominators.dominates(atomics[idx].bb, ic.bb)
        }) || scope_entry_bb.map_or(false, |entry| {
            dominators.dominates(entry, ic.bb) || entry == ic.bb
        });
        if dominated_by_any {
            actions.push(StepAction::InlinedCall {
                callee_name: ic.callee_name.clone(),
                callee_actions: ic.callee_actions.clone(),
                bb: ic.bb.as_u32(),
            });
            consumed_ics.insert(ici);
        }
    }

    actions
}
