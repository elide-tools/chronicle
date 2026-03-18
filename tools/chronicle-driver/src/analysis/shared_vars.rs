//! Cross-reference atomic operations across functions to find shared variables.
//!
//! A "shared variable" is an atomic location accessed by 2+ distinct functions,
//! indicating cross-actor shared state. This is the foundation for multi-actor
//! TLA+ specs: each shared variable becomes a TLA+ variable, and each function
//! that accesses it becomes an action on that variable.

use std::collections::BTreeMap;

use super::concurrent_ops::{ProtocolStep, StepAction};

/// A shared variable: an atomic location accessed by 2+ functions.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
pub struct SharedVariable {
    /// Normalized place path, e.g. "inner.pending"
    pub place: String,
    /// Atomic type, e.g. "AtomicBool"
    pub atomic_type: String,
    /// Functions that access this variable.
    pub accessed_by: Vec<String>,
    /// Methods used on this variable (e.g. ["swap", "load", "store"]).
    pub methods_used: Vec<String>,
    /// Orderings used.
    pub orderings_used: Vec<String>,
}

/// Per-variable accumulator used during the grouping pass.
struct VarAccum {
    atomic_type: String,
    functions: BTreeMap<String, ()>,
    methods: BTreeMap<String, ()>,
    orderings: BTreeMap<String, ()>,
}

/// Identify shared variables from a set of protocol steps.
///
/// Groups atomic operations by normalized place path (stripping `self.` prefix),
/// then filters to variables accessed by 2+ distinct functions.
pub fn identify_shared_variables(steps: &[ProtocolStep]) -> Vec<SharedVariable> {
    let mut vars: BTreeMap<String, VarAccum> = BTreeMap::new();

    for step in steps {
        collect_from_actions(&step.function_name, &step.actions, &mut vars);
    }

    // Filter to variables accessed by 2+ distinct functions and build output.
    let mut result: Vec<SharedVariable> = vars
        .into_iter()
        .filter(|(_, acc)| acc.functions.len() >= 2)
        .map(|(place, acc)| SharedVariable {
            place,
            atomic_type: acc.atomic_type,
            accessed_by: acc.functions.into_keys().collect(),
            methods_used: acc.methods.into_keys().collect(),
            orderings_used: acc.orderings.into_keys().collect(),
        })
        .collect();

    // Sort by number of accessing functions (descending) for most-contended-first output.
    result.sort_by(|a, b| b.accessed_by.len().cmp(&a.accessed_by.len()));
    result
}

/// Normalize a place path to its final field name for cross-function grouping.
///
/// MIR places vary wildly across functions for the same logical field:
/// - `(*_4).pending` and `(*_3).pending` — same field, different locals
/// - `(*(*(*_8).might_block))` — deeply nested dereference chain
/// - `self.inner.pending` — dotted path from self
/// - `(*self).inner.wakeup_flag` — deref self variant
///
/// Strategy:
/// 1. Recursively strip ALL `(*...)` dereference wrapping
/// 2. Strip leading `_N.` local-variable prefixes
/// 3. Strip `self.` prefix
/// 4. Take the last dot-separated component as the canonical key
/// 5. If the result is just a bare local `_N` (no field access), keep raw place
fn normalize_place(place: &str) -> String {
    let s = place.trim();

    // Step 1: Recursively strip outer `(*...)` dereference wrappers.
    let s = strip_derefs(s);

    // Step 2: Strip leading `_N.` MIR local prefixes (e.g. `_4.pending` -> `pending`).
    let s = strip_local_prefix(&s);

    // Step 3: Strip `self.` prefix.
    let s = s.strip_prefix("self.").unwrap_or(&s);

    // Step 4: Take the last dot-separated field name.
    let last = match s.rfind('.') {
        Some(pos) => &s[pos + 1..],
        None => s,
    };

    // Step 5: If we ended up with just a bare MIR local like `_3`, keep the
    // original raw place so we don't falsely merge unrelated locals.
    if is_bare_local(last) {
        place.trim().to_string()
    } else {
        last.to_string()
    }
}

/// Recursively strip `(*...)` dereference wrappers from a place string.
///
/// `(*(*(*_8).might_block))` → `(*(*_8).might_block)` → `(*_8).might_block`
/// → `_8.might_block` (final deref stripped, then dot-prefix handling takes over)
fn strip_derefs(s: &str) -> String {
    let mut current = s.to_string();
    loop {
        let trimmed = current.trim();
        if trimmed.starts_with("(*") && trimmed.ends_with(')') {
            // Remove outer `(*` and trailing `)`.
            let inner = &trimmed[2..trimmed.len() - 1];
            current = inner.to_string();
        } else {
            break;
        }
    }
    current
}

/// Strip a leading `_N.` MIR local-variable prefix.
///
/// `_4.pending` → `pending`, `_8` → `_8` (no dot, keep as-is).
fn strip_local_prefix(s: &str) -> String {
    if s.starts_with('_') {
        if let Some(dot_pos) = s.find('.') {
            let prefix = &s[1..dot_pos];
            if !prefix.is_empty() && prefix.chars().all(|c| c.is_ascii_digit()) {
                return s[dot_pos + 1..].to_string();
            }
        }
    }
    s.to_string()
}

/// Check if a string is a bare MIR local variable reference like `_3`, `_12`.
fn is_bare_local(s: &str) -> bool {
    if let Some(rest) = s.strip_prefix('_') {
        !rest.is_empty() && rest.chars().all(|c| c.is_ascii_digit())
    } else {
        false
    }
}

/// Recursively collect atomic ops from a list of actions (handles nested branches).
fn collect_from_actions(
    function_name: &str,
    actions: &[StepAction],
    vars: &mut BTreeMap<String, VarAccum>,
) {
    for action in actions {
        match action {
            StepAction::AtomicOp {
                place,
                atomic_type,
                method,
                ordering,
                ordering2,
                ..
            } => {
                let normalized = normalize_place(place);
                let acc = vars.entry(normalized).or_insert_with(|| VarAccum {
                    atomic_type: atomic_type.clone(),
                    functions: BTreeMap::new(),
                    methods: BTreeMap::new(),
                    orderings: BTreeMap::new(),
                });
                acc.functions.insert(function_name.to_string(), ());
                acc.methods.insert(method.clone(), ());
                acc.orderings.insert(ordering.clone(), ());
                if let Some(ord2) = ordering2 {
                    acc.orderings.insert(ord2.clone(), ());
                }
            }
            StepAction::Branch {
                true_actions,
                false_actions,
                ..
            } => {
                collect_from_actions(function_name, true_actions, vars);
                collect_from_actions(function_name, false_actions, vars);
            }
            StepAction::SideEffect { .. } => {
                // Side effects are not atomic variables; skip.
            }
            StepAction::InlinedCall { callee_actions, .. } => {
                // Recurse into the inlined callee's actions.
                collect_from_actions(function_name, callee_actions, vars);
            }
        }
    }
}
