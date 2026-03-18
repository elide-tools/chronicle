use rustc_middle::mir::{Body, ConstValue, Operand, Rvalue, StatementKind, TerminatorKind};
use rustc_middle::ty::{self, TyCtxt};
use rustc_span::def_id::LocalDefId;
use rustc_span::source_map::Spanned;

/// A single atomic operation found in MIR.
#[derive(serde::Serialize, serde::Deserialize)]
pub struct AtomicOp {
    /// Basic block index (for display).
    pub bb: String,
    /// e.g. "AtomicBool", "AtomicU64"
    pub atomic_type: String,
    /// e.g. "swap", "load", "store", "compare_exchange"
    pub method: String,
    /// e.g. "SeqCst", "Acquire", "Release"
    pub ordering: String,
    /// Second ordering for compare_exchange/compare_exchange_weak.
    pub ordering2: Option<String>,
    /// Resolved value argument for store/swap/fetch_*/compare_exchange.
    pub value: Option<String>,
    /// Human-readable place description like "self.inner.pending".
    pub place_description: String,
    /// Source location string.
    pub span: String,
}

/// Atomic types we care about.
const ATOMIC_TYPES: &[&str] = &[
    "AtomicBool",
    "AtomicU8",
    "AtomicU16",
    "AtomicU32",
    "AtomicU64",
    "AtomicUsize",
    "AtomicI8",
    "AtomicI16",
    "AtomicI32",
    "AtomicI64",
    "AtomicIsize",
    "AtomicPtr",
];

/// Methods on atomic types that involve memory ordering.
const ATOMIC_METHODS: &[&str] = &[
    "swap",
    "load",
    "store",
    "compare_exchange",
    "compare_exchange_weak",
    "fetch_add",
    "fetch_sub",
    "fetch_and",
    "fetch_or",
    "fetch_xor",
];

/// Walk a MIR body and find all atomic operations.
pub fn extract_atomic_ops<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    def_id: LocalDefId,
) -> Vec<AtomicOp> {
    let mut results = Vec::new();
    let source_map = tcx.sess.source_map();
    let fn_name = tcx.def_path_str(def_id.to_def_id());

    for (bb_idx, bb_data) in body.basic_blocks.iter_enumerated() {
        let Some(ref terminator) = bb_data.terminator else {
            continue;
        };

        let TerminatorKind::Call {
            ref func,
            ref args,
            ..
        } = terminator.kind
        else {
            continue;
        };

        // Resolve the callee's DefId.
        let Some(callee_def_id) = resolve_callee(tcx, body, func) else {
            continue;
        };

        let callee_path = tcx.def_path_str(callee_def_id);

        // Check if this is an atomic operation.
        // The path looks like `core::sync::atomic::AtomicBool::swap` or similar.
        if !callee_path.contains("::sync::atomic::") {
            continue;
        }

        let (atomic_type, method) = match parse_atomic_callee(&callee_path) {
            Some(pair) => pair,
            None => continue,
        };

        // Extract orderings from arguments.
        let (ordering, ordering2) = extract_orderings(tcx, body, args, &method);

        // Extract the value argument for methods that have one.
        let value = match method.as_str() {
            "store" | "swap" => {
                // args[1] is the value (args[0] is &self)
                if args.len() > 1 {
                    Some(resolve_value(tcx, body, &args[1].node))
                } else {
                    None
                }
            }
            "compare_exchange" | "compare_exchange_weak" => {
                // args[2] is the new value
                if args.len() > 2 {
                    Some(resolve_value(tcx, body, &args[2].node))
                } else {
                    None
                }
            }
            "fetch_add" | "fetch_sub" | "fetch_and" | "fetch_or" | "fetch_xor" => {
                if args.len() > 1 {
                    Some(resolve_value(tcx, body, &args[1].node))
                } else {
                    None
                }
            }
            _ => None, // load has no value arg
        };

        // Try to describe the self/place being operated on.
        let place_description = if !args.is_empty() {
            describe_operand(tcx, body, &args[0].node)
        } else {
            "unknown".to_string()
        };

        let span = source_map
            .span_to_diagnostic_string(terminator.source_info.span);

        let _ = &fn_name; // used for context if needed

        results.push(AtomicOp {
            bb: format!("bb{}", bb_idx.as_u32()),
            atomic_type: atomic_type.to_string(),
            method: method.to_string(),
            ordering,
            ordering2,
            value,
            place_description,
            span,
        });
    }

    results
}

/// Resolve a call's func operand to a DefId.
fn resolve_callee<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    func: &Operand<'tcx>,
) -> Option<rustc_span::def_id::DefId> {
    let ty = func.ty(body, tcx);
    match ty.kind() {
        ty::TyKind::FnDef(def_id, _) => Some(*def_id),
        _ => None,
    }
}

/// Parse a callee path like `core::sync::atomic::AtomicBool::swap` into ("AtomicBool", "swap").
fn parse_atomic_callee(path: &str) -> Option<(String, String)> {
    // Split the path and look for a known atomic type followed by a known method.
    let segments: Vec<&str> = path.split("::").collect();
    // We need at least something like [..., "AtomicBool", "swap"]
    if segments.len() < 2 {
        return None;
    }

    let method_seg = segments[segments.len() - 1];
    let type_seg = segments[segments.len() - 2];

    // Strip any generic suffix from the type segment (e.g. "AtomicPtr" is fine as-is).
    let type_name = type_seg.split('<').next().unwrap_or(type_seg);

    if ATOMIC_TYPES.contains(&type_name) && ATOMIC_METHODS.contains(&method_seg) {
        Some((type_name.to_string(), method_seg.to_string()))
    } else {
        None
    }
}

/// Extract ordering argument(s) from the call args.
///
/// For most atomic methods, the ordering is the last argument.
/// For compare_exchange/compare_exchange_weak, the last two arguments are orderings.
pub fn extract_orderings<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    args: &[Spanned<Operand<'tcx>>],
    method: &str,
) -> (String, Option<String>) {
    let is_cmpxchg = method == "compare_exchange" || method == "compare_exchange_weak";

    if is_cmpxchg && args.len() >= 2 {
        let ord1 = resolve_ordering(tcx, body, &args[args.len() - 2].node);
        let ord2 = resolve_ordering(tcx, body, &args[args.len() - 1].node);
        (ord1, Some(ord2))
    } else if !args.is_empty() {
        let ord = resolve_ordering(tcx, body, &args[args.len() - 1].node);
        (ord, None)
    } else {
        ("unknown".to_string(), None)
    }
}

/// Try to resolve the value argument of a store/swap/fetch_* call.
/// For booleans: "true"/"false". For integers: decimal string.
pub fn resolve_value<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    operand: &Operand<'tcx>,
) -> String {
    match operand {
        Operand::Constant(constant) => scalar_from_const(constant),
        Operand::Copy(place) | Operand::Move(place) => {
            // Trace back through the local's assignment to find the constant.
            let local = place.local;
            for bb_data in body.basic_blocks.iter() {
                for stmt in &bb_data.statements {
                    if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                        if lhs.local == local && lhs.projection.is_empty() {
                            if let Rvalue::Use(op) = rval {
                                if let Operand::Constant(c) = op {
                                    return scalar_from_const(c);
                                }
                                // Recurse one level through Copy/Move.
                                if let Operand::Copy(_) | Operand::Move(_) = op {
                                    return resolve_value(tcx, body, op);
                                }
                            }
                        }
                    }
                }
            }
            "unknown".to_string()
        }
        _ => "unknown".to_string(),
    }
}

/// Extract a scalar value from a MIR constant as a human-readable string.
/// Booleans → "true"/"false", integers → decimal.
fn scalar_from_const(constant: &rustc_middle::mir::ConstOperand<'_>) -> String {
    if let rustc_middle::mir::Const::Val(val, _ty) = constant.const_ {
        if let ConstValue::Scalar(scalar) = val {
            // Try bool first (scalar 0 or 1 with bool type).
            if let Some(b) = scalar.to_bool().discard_err() {
                return if b { "true".to_string() } else { "false".to_string() };
            }
            // Try integer widths.
            if let Some(n) = scalar.to_u8().discard_err() {
                return n.to_string();
            }
            if let Some(n) = scalar.to_u16().discard_err() {
                return n.to_string();
            }
            if let Some(n) = scalar.to_u32().discard_err() {
                return n.to_string();
            }
            if let Some(n) = scalar.to_u64().discard_err() {
                return n.to_string();
            }
            if let Some(n) = scalar.to_u128().discard_err() {
                return n.to_string();
            }
        }
    }
    "unknown".to_string()
}

/// Try to resolve an operand to an Ordering variant name.
///
/// In MIR, the ordering argument is typically a local that was assigned from a constant.
/// We trace back to find the constant value.
fn resolve_ordering<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    operand: &Operand<'tcx>,
) -> String {
    match operand {
        Operand::Constant(constant) => ordering_from_const(tcx, constant),
        Operand::Copy(place) | Operand::Move(place) => {
            // Trace back through the local's assignment to find the constant.
            let local = place.local;
            for bb_data in body.basic_blocks.iter() {
                for stmt in &bb_data.statements {
                    if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                        if lhs.local == local && lhs.projection.is_empty() {
                            // Direct constant assignment: _x = const Ordering::SeqCst
                            if let Rvalue::Use(op) = rval {
                                if let Operand::Constant(c) = op {
                                    return ordering_from_const(tcx, c);
                                }
                            }
                            // With mir_opt_level=0, the ordering may be an Aggregate (enum variant
                            // construction) rather than a folded constant. The Debug representation
                            // looks like `std::sync::atomic::Ordering::SeqCst`.
                            if let Rvalue::Aggregate(box kind, _) = rval {
                                if let rustc_middle::mir::AggregateKind::Adt(def_id, variant_idx, _, _, _) = kind {
                                    let adt_path = tcx.def_path_str(*def_id);
                                    if adt_path.contains("Ordering") {
                                        let adt_def = tcx.adt_def(*def_id);
                                        let variant = &adt_def.variants()[*variant_idx];
                                        return variant.name.to_string();
                                    }
                                }
                            }
                        }
                    }
                }
            }
            "unknown".to_string()
        }
        _ => "unknown".to_string(),
    }
}

/// Extract the ordering variant name from a MIR constant.
fn ordering_from_const<'tcx>(
    _tcx: TyCtxt<'tcx>,
    constant: &rustc_middle::mir::ConstOperand<'tcx>,
) -> String {
    // The type should be `core::sync::atomic::Ordering`.
    let ty = constant.const_.ty();
    let ty_str = format!("{ty:?}");
    if !ty_str.contains("Ordering") {
        return "unknown".to_string();
    }

    // Try to extract the discriminant value from the constant.
    // Ordering variants: Relaxed=0, Release=1, Acquire=2, AcqRel=3, SeqCst=4
    if let rustc_middle::mir::Const::Val(val, _ty) = constant.const_ {
        if let ConstValue::Scalar(scalar) = val {
            if let Some(n) = scalar.to_u8().discard_err() {
                return match n {
                    0 => "Relaxed".to_string(),
                    1 => "Release".to_string(),
                    2 => "Acquire".to_string(),
                    3 => "AcqRel".to_string(),
                    4 => "SeqCst".to_string(),
                    _ => format!("Ordering({n})"),
                };
            }
        }
    }

    "unknown".to_string()
}

/// Produce a human-readable description of an operand (best-effort).
/// For the `self` argument of an atomic call, traces back through assignments
/// to find the original field path.
pub fn describe_operand<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    operand: &Operand<'tcx>,
) -> String {
    match operand {
        Operand::Copy(place) | Operand::Move(place) => {
            // If this is a bare local with no projections, try to trace it back
            // to its assignment to find the original place with projections.
            if place.projection.is_empty() {
                if let Some(origin) = trace_local_origin(body, place.local) {
                    return describe_place(tcx, body, &origin);
                }
            }
            describe_place(tcx, body, place)
        }
        Operand::Constant(c) => format!("{c:?}"),
        _ => "unknown".to_string(),
    }
}

/// Trace a local back to its original place assignment.
/// Follows chains like: _3 = &(*_1).0.1 -> returns the place (*_1).0.1
fn trace_local_origin<'tcx>(
    body: &Body<'tcx>,
    local: rustc_middle::mir::Local,
) -> Option<rustc_middle::mir::Place<'tcx>> {
    for bb_data in body.basic_blocks.iter() {
        for stmt in &bb_data.statements {
            if let StatementKind::Assign(box (lhs, ref rval)) = stmt.kind {
                if lhs.local == local && lhs.projection.is_empty() {
                    match rval {
                        Rvalue::Use(Operand::Copy(place) | Operand::Move(place)) => {
                            // Recurse if needed.
                            if place.projection.is_empty() {
                                if let Some(deeper) = trace_local_origin(body, place.local) {
                                    return Some(deeper);
                                }
                            }
                            return Some(*place);
                        }
                        Rvalue::Ref(_, _, place) | Rvalue::RawPtr(_, place) => {
                            if place.projection.is_empty() {
                                if let Some(deeper) = trace_local_origin(body, place.local) {
                                    return Some(deeper);
                                }
                            }
                            return Some(*place);
                        }
                        _ => {}
                    }
                }
            }
        }
    }
    None
}

/// Produce a human-readable description of a Place, using field names where possible.
/// Recursively resolves locals through assignments to produce full paths like `self.inner.pending`.
fn describe_place<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    place: &rustc_middle::mir::Place<'tcx>,
) -> String {
    describe_place_inner(tcx, body, place, 0)
}

fn describe_place_inner<'tcx>(
    tcx: TyCtxt<'tcx>,
    body: &Body<'tcx>,
    place: &rustc_middle::mir::Place<'tcx>,
    depth: usize,
) -> String {
    use rustc_middle::mir::ProjectionElem;

    // Resolve the base local.
    let mut desc = if place.local.as_u32() == 1 {
        "self".to_string()
    } else if depth < 8 {
        // Try to trace this local back to a Place with more context.
        if let Some(origin) = trace_local_origin(body, place.local) {
            describe_place_inner(tcx, body, &origin, depth + 1)
        } else {
            format!("_{}", place.local.as_u32())
        }
    } else {
        format!("_{}", place.local.as_u32())
    };

    // Walk projections, tracking the current type to resolve field names.
    let mut current_ty = rustc_middle::mir::PlaceTy::from_ty(body.local_decls[place.local].ty);

    for proj in place.projection.iter() {
        match proj {
            ProjectionElem::Field(field, _ty) => {
                let field_name = resolve_field_name(tcx, current_ty.ty, field);
                desc.push_str(&format!(".{field_name}"));
            }
            ProjectionElem::Deref => {
                desc = format!("(*{desc})");
            }
            ProjectionElem::Index(local) => {
                desc.push_str(&format!("[_{}]", local.as_u32()));
            }
            ProjectionElem::Downcast(Some(sym), _) => {
                desc.push_str(&format!(" as {sym}"));
            }
            ProjectionElem::Downcast(None, idx) => {
                desc.push_str(&format!(" as variant#{}", idx.as_u32()));
            }
            _ => {
                desc.push_str(".<proj>");
            }
        }
        current_ty = current_ty.projection_ty(tcx, proj);
    }

    desc
}

/// Resolve a field index to its name using the ADT definition.
fn resolve_field_name<'tcx>(
    _tcx: TyCtxt<'tcx>,
    ty: rustc_middle::ty::Ty<'tcx>,
    field: rustc_abi::FieldIdx,
) -> String {
    // Peel references and pointers to get to the ADT type.
    let peeled = ty.peel_refs();
    match peeled.kind() {
        ty::TyKind::Adt(adt_def, _) => {
            // For structs, use variant 0. For enums, we'd need the downcast index.
            if adt_def.is_struct() {
                let variant = adt_def.non_enum_variant();
                if let Some(field_def) = variant.fields.get(field) {
                    return field_def.name.to_string();
                }
            }
            // For enums or if field not found, fall back to index.
            format!("{}", field.as_u32())
        }
        ty::TyKind::Tuple(_) => format!("{}", field.as_u32()),
        ty::TyKind::Closure(_, _) => {
            format!("{}", field.as_u32())
        }
        _ => format!("{}", field.as_u32()),
    }
}
