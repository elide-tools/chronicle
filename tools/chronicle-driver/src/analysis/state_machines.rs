#![allow(dead_code)]

use rustc_data_structures::graph::dominators::Dominators;
use rustc_middle::mir::{BasicBlock, Body, Rvalue, StatementKind, TerminatorKind};
use rustc_middle::ty::TyCtxt;
use rustc_span::def_id::LocalDefId;
use std::collections::HashMap;

/// A single state machine transition found in MIR.
#[derive(serde::Serialize, serde::Deserialize)]
pub struct StateTransition {
    /// Enum type name (e.g. "ProtocolState").
    pub machine_name: String,
    /// Full DefId path for cross-referencing.
    pub machine_def_id: String,
    /// Source state (variant being matched on), if determinable.
    pub from_variant: Option<String>,
    /// Target state (variant being constructed).
    pub to_variant: String,
    /// Containing function name.
    pub function_name: String,
    /// Source location string.
    pub span: String,
    /// Description of enclosing guard conditions, if any.
    pub guard_description: Option<String>,
}

/// Standard library enum paths to exclude from state transition extraction.
/// These appear in almost every function body and are not domain state machines.
const STDLIB_ENUM_BLOCKLIST: &[&str] = &[
    "std::option::Option",
    "core::option::Option",
    "std::result::Result",
    "core::result::Result",
    "std::sync::atomic::Ordering",
    "core::sync::atomic::Ordering",
    "std::task::Poll",
    "core::task::Poll",
    "std::cmp::Ordering",
    "core::cmp::Ordering",
    "std::io::ErrorKind",
    "std::net::SocketAddr",
    "core::net::SocketAddr",
    "std::net::IpAddr",
    "core::net::IpAddr",
    "std::borrow::Cow",
    "alloc::borrow::Cow",
    "std::ops::ControlFlow",
    "core::ops::ControlFlow",
    "std::ops::Bound",
    "core::ops::Bound",
    "std::num::IntErrorKind",
    "core::num::IntErrorKind",
];

/// Walk a MIR body and find all enum variant constructions and discriminant reads.
///
/// Filters out standard library enums by default. The `CHRONICLE_MACHINES` env var
/// can further restrict to specific machine names.
pub fn extract_state_transitions<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    def_id: LocalDefId,
) -> Vec<StateTransition> {
    let mut results = Vec::new();
    let source_map = tcx.sess.source_map();
    let fn_name = tcx.def_path_str(def_id.to_def_id());

    // Optionally filter to specific machine type paths.
    let filter_machines: Option<Vec<String>> = std::env::var("CHRONICLE_MACHINES")
        .ok()
        .map(|s| s.split(',').map(|m| m.trim().to_string()).collect());

    // First pass: collect discriminant reads keyed by the local they're assigned to.
    let mut discriminant_reads: Vec<DiscriminantRead> = Vec::new();

    for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
        for stmt in &bb_data.statements {
            if let StatementKind::Assign(box (lhs, Rvalue::Discriminant(place))) = &stmt.kind {
                let place_ty = place.ty(body, tcx).ty;
                let ty_str = format!("{place_ty:?}");
                discriminant_reads.push(DiscriminantRead {
                    bb: bb_idx,
                    local: lhs.local,
                    enum_type: ty_str,
                    place: *place,
                });
            }
        }
    }

    // Build SwitchInt map: for each discriminant local that is used in a SwitchInt,
    // map discriminant values to target basic blocks.
    let switch_targets = build_switch_targets(tcx, body, &discriminant_reads);

    // Get the dominator tree.
    let dominators = body.basic_blocks.dominators();

    // Second pass: find all Aggregate(Adt) assignments (enum variant construction).
    for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
        for stmt in &bb_data.statements {
            let StatementKind::Assign(box (_lhs, ref rvalue)) = stmt.kind else {
                continue;
            };
            let Rvalue::Aggregate(box ref kind, _) = *rvalue else {
                continue;
            };
            let rustc_middle::mir::AggregateKind::Adt(
                adt_def_id,
                variant_idx,
                _args,
                _user_ty,
                _field,
            ) = *kind
            else {
                continue;
            };

            let adt_def = tcx.adt_def(adt_def_id);

            // Only care about enums.
            if !adt_def.is_enum() {
                continue;
            }

            let machine_path = tcx.def_path_str(adt_def_id);

            // Filter out standard library enums.
            if STDLIB_ENUM_BLOCKLIST.iter().any(|blocked| machine_path == *blocked) {
                continue;
            }

            // Apply allowlist filter if CHRONICLE_MACHINES is set.
            if let Some(ref filter) = filter_machines {
                if !filter.iter().any(|m| machine_path.contains(m.as_str())) {
                    continue;
                }
            }

            let machine_name = machine_path
                .rsplit("::")
                .next()
                .unwrap_or(&machine_path)
                .to_string();

            let variant_name = adt_def.variant(variant_idx).name.to_string();

            let span = source_map.span_to_diagnostic_string(stmt.source_info.span);

            // Determine source state and guard conditions by walking the dominator tree.
            let target_type = format!("{:?}", tcx.type_of(adt_def_id).instantiate_identity());
            let (from_variant, guard_description) =
                find_source_state_and_guards(tcx, body, &adt_def, &target_type, bb_idx, &switch_targets, dominators);

            results.push(StateTransition {
                machine_name,
                machine_def_id: machine_path,
                from_variant,
                to_variant: variant_name,
                function_name: fn_name.clone(),
                span,
                guard_description,
            });
        }
    }

    results
}

/// A discriminant read found in the MIR.
struct DiscriminantRead<'tcx> {
    bb: BasicBlock,
    local: rustc_middle::mir::Local,
    enum_type: String,
    place: rustc_middle::mir::Place<'tcx>,
}

/// Maps (discriminant local, discriminant value) -> (target basic block, variant name).
struct SwitchTarget {
    /// The enum type string for matching.
    enum_type: String,
    /// The basic block that the SwitchInt branch targets.
    target_bb: BasicBlock,
    /// The variant name this branch corresponds to.
    variant_name: String,
}

/// Build a mapping from SwitchInt branches to variant names for all discriminant-based switches.
fn build_switch_targets<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    discriminant_reads: &[DiscriminantRead<'tcx>],
) -> Vec<SwitchTarget> {
    let mut targets = Vec::new();

    for bb_data in body.basic_blocks.iter() {
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };
        let TerminatorKind::SwitchInt {
            ref discr,
            targets: ref switch_targets,
        } = terminator.kind
        else {
            continue;
        };

        // Check if the discriminant operand matches one of our reads.
        let local = match discr {
            rustc_middle::mir::Operand::Copy(place) | rustc_middle::mir::Operand::Move(place) => {
                place.local
            }
            _ => continue,
        };

        for dr in discriminant_reads {
            if dr.local != local {
                continue;
            }

            // This SwitchInt uses a discriminant of this enum type.
            // Try to resolve the ADT from the place's type.
            let place_ty = dr.place.ty(body, tcx).ty;
            let adt_def = match place_ty.kind() {
                rustc_middle::ty::TyKind::Adt(adt_def, _) => adt_def,
                _ => continue,
            };

            if !adt_def.is_enum() {
                continue;
            }

            // Map discriminant values to variant names.
            let discr_to_variant: HashMap<u128, String> = adt_def
                .discriminants(tcx)
                .map(|(variant_idx, discr)| {
                    let name = adt_def.variant(variant_idx).name.to_string();
                    (discr.val, name)
                })
                .collect();

            // For each branch in the SwitchInt, record the target.
            for (value, target_bb) in switch_targets.iter() {
                if let Some(variant_name) = discr_to_variant.get(&value) {
                    targets.push(SwitchTarget {
                        enum_type: dr.enum_type.clone(),
                        target_bb,
                        variant_name: variant_name.clone(),
                    });
                }
            }
        }
    }

    targets
}

/// Walk the dominator tree from `construction_bb` upward, looking for a basic block
/// that is a target of a SwitchInt on the same enum type.
/// Also collects SwitchInt guard conditions along the dominator path between the
/// construction and the source state branch.
fn find_source_state_and_guards<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    adt_def: &rustc_middle::ty::AdtDef<'tcx>,
    target_type: &str,
    construction_bb: BasicBlock,
    switch_targets: &[SwitchTarget],
    dominators: &Dominators<BasicBlock>,
) -> (Option<String>, Option<String>) {
    let _ = (tcx, adt_def); // available for future refinement
    let source_map = tcx.sess.source_map();

    // Walk up the dominator tree from the construction bb, collecting SwitchInt
    // conditions along the way.
    let mut current = construction_bb;
    let entry = BasicBlock::from_u32(0);
    let mut guards: Vec<String> = Vec::new();

    loop {
        // Check if current bb is a target of a SwitchInt on the same enum type.
        for st in switch_targets {
            if st.target_bb == current && st.enum_type == target_type {
                let guard_desc = if guards.is_empty() {
                    None
                } else {
                    Some(guards.join(" && "))
                };
                return (Some(st.variant_name.clone()), guard_desc);
            }
        }

        // Move to the immediate dominator.
        if current == entry {
            break;
        }
        let Some(idom) = dominators.immediate_dominator(current) else {
            break;
        };
        if idom == current {
            break;
        }

        // Check if the dominator has a SwitchInt terminator (non-discriminant guard).
        // If so, and the current bb is one of its targets, record the guard condition.
        if let Some(ref terminator) = body[idom].terminator {
            if let TerminatorKind::SwitchInt {
                ref discr,
                ref targets,
            } = terminator.kind
            {
                // Check this isn't a discriminant switch on our target enum.
                let is_our_discriminant = switch_targets.iter().any(|st| {
                    st.enum_type == target_type
                        && targets.all_targets().contains(&st.target_bb)
                });

                if !is_our_discriminant {
                    // This is a guard condition. Determine which branch we're on.
                    let span_str =
                        source_map.span_to_diagnostic_string(terminator.source_info.span);

                    // Describe the discriminant being switched on.
                    let discr_desc = match discr {
                        rustc_middle::mir::Operand::Copy(place)
                        | rustc_middle::mir::Operand::Move(place) => {
                            format!("_{}", place.local.as_u32())
                        }
                        _ => "?".to_string(),
                    };

                    // Find which value leads to our branch.
                    // `current` might not be a direct target — it could be dominated
                    // by one of the targets. Check if current == target or is
                    // dominated by it.
                    let mut branch_val = None;
                    for (val, target) in targets.iter() {
                        if target == current || dominators.dominates(target, current) {
                            branch_val = Some(format!("{discr_desc}=={val}"));
                            break;
                        }
                    }
                    if branch_val.is_none() {
                        let otherwise = targets.otherwise();
                        if otherwise == current || dominators.dominates(otherwise, current) {
                            branch_val = Some(format!("{discr_desc}==otherwise"));
                        }
                    }

                    if let Some(val) = branch_val {
                        guards.push(format!("{val} ({span_str})"));
                    }
                }
            }
        }

        current = idom;
    }

    let guard_desc = if guards.is_empty() {
        None
    } else {
        Some(guards.join(" && "))
    };
    (None, guard_desc)
}
