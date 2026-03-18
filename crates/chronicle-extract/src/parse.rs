//! Source-level extraction of `#[chronicle::*]` annotations using `syn`.

use chronicle::ir::*;
use syn::{Expr, ExprLit, Lit, Meta, MetaNameValue};

/// Parse a single `.rs` file and extract all chronicle annotations.
///
/// `rel_path` is the path relative to the workspace root (for IR metadata).
pub fn extract_file(
  source: &str,
  rel_path: &str,
) -> (
  Vec<Machine>,
  Vec<Protocol>,
  Vec<AnnotatedTransition>,
  Vec<AnnotatedInvariant>,
  Vec<AnnotatedStep>,
  Vec<Composition>,
) {
  let Ok(file) = syn::parse_file(source) else {
    return Default::default();
  };

  let mut machines = Vec::new();
  let mut protocols = Vec::new();
  let mut transitions = Vec::new();
  let mut invariants = Vec::new();
  let mut steps = Vec::new();
  let mut compositions = Vec::new();

  for item in &file.items {
    match item {
      syn::Item::Enum(item_enum) => {
        if let Some(machine) = try_extract_machine(item_enum, rel_path) {
          machines.push(machine);
        }
      }
      syn::Item::Struct(item_struct) => {
        if let Some(proto) = try_extract_protocol(item_struct, rel_path) {
          protocols.push(proto);
        }
        if let Some(comp) = try_extract_composition(item_struct, rel_path) {
          compositions.push(comp);
        }
      }
      syn::Item::Fn(item_fn) => {
        extract_fn_annotations(item_fn, rel_path, &mut transitions, &mut invariants, &mut steps);
      }
      syn::Item::Impl(item_impl) => {
        for impl_item in &item_impl.items {
          if let syn::ImplItem::Fn(method) = impl_item {
            let fake_fn = method_to_item_fn(method);
            extract_fn_annotations(
              &fake_fn,
              rel_path,
              &mut transitions,
              &mut invariants,
              &mut steps,
            );
          }
        }
      }
      _ => {}
    }
  }

  (machines, protocols, transitions, invariants, steps, compositions)
}

fn extract_fn_annotations(
  item_fn: &syn::ItemFn,
  rel_path: &str,
  transitions: &mut Vec<AnnotatedTransition>,
  invariants: &mut Vec<AnnotatedInvariant>,
  steps: &mut Vec<AnnotatedStep>,
) {
  if let Some(t) = try_extract_transition(item_fn, rel_path) {
    transitions.push(t);
  }
  if let Some(inv) = try_extract_invariant(item_fn, rel_path) {
    invariants.push(inv);
  }
  if let Some(s) = try_extract_protocol_step(item_fn, rel_path) {
    steps.push(s);
  }
}

/// Intermediate transition data before linking to a machine.
#[derive(Debug)]
pub struct AnnotatedTransition {
  pub machine: String,
  pub transition: Transition,
}

/// Intermediate invariant data before linking to a machine.
#[derive(Debug)]
pub struct AnnotatedInvariant {
  pub machine: String,
  pub invariant: Invariant,
}

/// Intermediate protocol step data before linking.
#[derive(Debug)]
pub struct AnnotatedStep {
  pub protocol: String,
  pub step: ProtocolStep,
}

// ---------------------------------------------------------------------------
// Machine extraction
// ---------------------------------------------------------------------------

fn try_extract_machine(item: &syn::ItemEnum, rel_path: &str) -> Option<Machine> {
  let attr = find_chronicle_attr(&item.attrs, "machine")?;
  let args = parse_kv_args(attr);

  let name = args.get("name")?.clone();
  let doc = args.get("doc").cloned();
  let line = item.ident.span().start().line;

  // Parse variable(...) declarations from the machine attribute.
  let variables = parse_variables(attr);

  let mut states = Vec::new();
  let mut transitions = Vec::new();

  for variant in &item.variants {
    let variant_name = variant.ident.to_string();

    // Extract doc comments from the variant
    let variant_doc = extract_doc_comment(&variant.attrs);

    // Extract field names for documentation
    let fields = extract_variant_fields(variant);

    // Parse #[state(...)] or #[chronicle::state(...)] attrs
    let state_attrs: Vec<_> = variant
      .attrs
      .iter()
      .filter(|a| is_state_or_chronicle_state(a))
      .collect();

    let mut initial = false;
    let mut initial_when = None;
    let mut terminal = false;

    for sa in &state_attrs {
      let parsed = parse_state_attr(sa);
      if parsed.initial {
        initial = true;
        if parsed.initial_when.is_some() {
          initial_when = parsed.initial_when.clone();
        }
      }
      if parsed.terminal {
        terminal = true;
      }
      for to in &parsed.transitions {
        transitions.push(Transition {
          from: variant_name.clone(),
          to: to.target.clone(),
          guard: to.guard.clone(),
          predicate: to.predicate.clone(),
          doc: None,
          function: None,
          function_file: None,
          function_line: None,
          effects: to.effects.clone(),
          fairness: to.fairness.clone(),
        });
      }
    }

    states.push(State {
      name: variant_name,
      doc: variant_doc,
      initial,
      initial_when,
      terminal,
      fields,
    });
  }

  Some(Machine {
    name,
    doc,
    file: rel_path.to_string(),
    line,
    states,
    transitions,
    invariants: Vec::new(),
    variables,
  })
}

// ---------------------------------------------------------------------------
// Protocol extraction
// ---------------------------------------------------------------------------

fn try_extract_protocol(item: &syn::ItemStruct, rel_path: &str) -> Option<Protocol> {
  let attr = find_chronicle_attr(&item.attrs, "protocol")?;
  let args = parse_kv_args(attr);
  let list_args = parse_list_args(attr);

  let name = args.get("name")?.clone();
  let doc = args.get("doc").cloned();
  let line = item.ident.span().start().line;
  let actors = list_args.get("actors").cloned().unwrap_or_default();
  let properties = parse_properties(attr);
  let variables = parse_variables(attr);

  Some(Protocol {
    name,
    doc,
    file: rel_path.to_string(),
    line,
    actors,
    properties,
    steps: Vec::new(),
    variables,
  })
}

// ---------------------------------------------------------------------------
// Composition extraction
// ---------------------------------------------------------------------------

fn try_extract_composition(item: &syn::ItemStruct, rel_path: &str) -> Option<Composition> {
  let attr = find_chronicle_attr(&item.attrs, "compose")?;
  let args = parse_kv_args(attr);
  let list_args = parse_list_args(attr);

  let name = args.get("name")?.clone();
  let doc = args.get("doc").cloned();
  let line = item.ident.span().start().line;
  let members = list_args.get("members").cloned().unwrap_or_default();
  let invariants = list_args.get("invariant").cloned().unwrap_or_default();

  // Also parse standalone `invariant = "..."` as a single entry.
  if let Some(inv) = args.get("invariant") {
    let mut all_invariants = invariants;
    all_invariants.push(inv.clone());
    return Some(Composition {
      name,
      doc,
      file: rel_path.to_string(),
      line,
      members,
      invariants: all_invariants,
    });
  }

  Some(Composition {
    name,
    doc,
    file: rel_path.to_string(),
    line,
    members,
    invariants,
  })
}

// ---------------------------------------------------------------------------
// Transition extraction
// ---------------------------------------------------------------------------

fn try_extract_transition(item: &syn::ItemFn, rel_path: &str) -> Option<AnnotatedTransition> {
  let attr = find_chronicle_attr(&item.attrs, "transition")?;
  let args = parse_kv_args(attr);

  let machine = args.get("machine")?.clone();
  let from = args.get("from")?.clone();
  let to = args.get("to")?.clone();
  let guard = args.get("guard").cloned();
  let predicate = args.get("predicate").cloned();
  let doc = args.get("doc").cloned();
  let fairness = args.get("fairness").cloned();
  let fn_name = item.sig.ident.to_string();
  let line = item.sig.ident.span().start().line;

  // Parse effect(...) list or effect = "..." single string
  let list_args = parse_list_args(attr);
  let effects = parse_effects(&args, &list_args);

  Some(AnnotatedTransition {
    machine,
    transition: Transition {
      from,
      to,
      guard,
      predicate,
      doc,
      function: Some(fn_name),
      function_file: Some(rel_path.to_string()),
      function_line: Some(line),
      effects,
      fairness,
    },
  })
}

// ---------------------------------------------------------------------------
// Invariant extraction
// ---------------------------------------------------------------------------

fn try_extract_invariant(item: &syn::ItemFn, rel_path: &str) -> Option<AnnotatedInvariant> {
  let attr = find_chronicle_attr(&item.attrs, "invariant")?;
  let args = parse_kv_args(attr);

  let machine = args.get("machine")?.clone();
  let doc = args.get("doc").cloned().unwrap_or_default();
  let predicate = args.get("predicate").cloned();
  let fn_name = item.sig.ident.to_string();
  let line = item.sig.ident.span().start().line;

  Some(AnnotatedInvariant {
    machine,
    invariant: Invariant {
      doc,
      function: fn_name,
      file: rel_path.to_string(),
      line,
      predicate,
    },
  })
}

// ---------------------------------------------------------------------------
// Protocol step extraction
// ---------------------------------------------------------------------------

fn try_extract_protocol_step(item: &syn::ItemFn, rel_path: &str) -> Option<AnnotatedStep> {
  let attr = find_chronicle_attr(&item.attrs, "protocol_step")?;
  let args = parse_kv_args(attr);
  let list_args = parse_list_args(attr);

  let protocol = args.get("protocol")?.clone();
  let actor = args.get("actor")?.clone();
  let ordering = args.get("ordering").cloned();
  let doc = args.get("doc").cloned();
  let precondition = args.get("precondition").cloned();
  let effect = args.get("effect").cloned();
  let fn_name = item.sig.ident.to_string();
  let line = item.sig.ident.span().start().line;

  let reads = list_args.get("reads").cloned().unwrap_or_default();
  let writes = list_args.get("writes").cloned().unwrap_or_default();

  Some(AnnotatedStep {
    protocol,
    step: ProtocolStep {
      actor,
      function: fn_name,
      ordering,
      doc,
      file: rel_path.to_string(),
      line,
      reads,
      writes,
      precondition,
      effect,
    },
  })
}

// ---------------------------------------------------------------------------
// Attribute parsing helpers
// ---------------------------------------------------------------------------

/// Find a `#[chronicle::X(...)]` attribute.
fn find_chronicle_attr<'a>(attrs: &'a [syn::Attribute], name: &str) -> Option<&'a syn::Attribute> {
  attrs.iter().find(|attr| {
    let path = attr.path();
    // Check `chronicle::name`
    let segments: Vec<_> = path.segments.iter().collect();
    if segments.len() == 2 && segments[0].ident == "chronicle" && segments[1].ident == name {
      return true;
    }
    // Also check bare `name` (for use within the chronicle crate itself)
    if segments.len() == 1 && segments[0].ident == name {
      return true;
    }
    false
  })
}

/// Parse `key = "value"` pairs from an attribute's token tree.
fn parse_kv_args(attr: &syn::Attribute) -> std::collections::HashMap<String, String> {
  let mut map = std::collections::HashMap::new();
  let Ok(nested) = attr.parse_args_with(
    syn::punctuated::Punctuated::<Meta, syn::Token![,]>::parse_terminated,
  ) else {
    // Fall back to raw token parsing
    return parse_kv_from_tokens(attr);
  };

  for meta in &nested {
    if let Meta::NameValue(MetaNameValue { path, value, .. }) = meta {
      if let Some(ident) = path.get_ident() {
        if let Some(s) = lit_str_value(value) {
          map.insert(ident.to_string(), s);
        }
      }
    }
  }
  map
}

/// Parse `name("a", "b", ...)` list arguments from an attribute.
fn parse_list_args(attr: &syn::Attribute) -> std::collections::HashMap<String, Vec<String>> {
  let mut map = std::collections::HashMap::new();
  let Ok(nested) = attr.parse_args_with(
    syn::punctuated::Punctuated::<Meta, syn::Token![,]>::parse_terminated,
  ) else {
    return map;
  };

  for meta in &nested {
    if let Meta::List(list) = meta {
      if let Some(ident) = list.path.get_ident() {
        let values = parse_string_list_from_tokens(&list.tokens);
        if !values.is_empty() {
          map.insert(ident.to_string(), values);
        }
      }
    }
  }
  map
}

/// Parse `property("name", safety|liveness, "doc", predicate = "...")` entries.
fn parse_properties(attr: &syn::Attribute) -> Vec<ProtocolProperty> {
  let mut props = Vec::new();
  let Ok(nested) = attr.parse_args_with(
    syn::punctuated::Punctuated::<Meta, syn::Token![,]>::parse_terminated,
  ) else {
    return props;
  };

  for meta in &nested {
    if let Meta::List(list) = meta {
      if list.path.is_ident("property") {
        if let Some(prop) = parse_single_property(&list.tokens) {
          props.push(prop);
        }
      }
    }
  }
  props
}

/// Parse `variable("name", "Type", init = "value", doc = "...")` entries
/// from a machine or protocol attribute.
fn parse_variables(attr: &syn::Attribute) -> Vec<Variable> {
  let mut vars = Vec::new();
  let Ok(nested) = attr.parse_args_with(
    syn::punctuated::Punctuated::<Meta, syn::Token![,]>::parse_terminated,
  ) else {
    return vars;
  };

  for meta in &nested {
    if let Meta::List(list) = meta {
      if list.path.is_ident("variable") {
        if let Some(var) = parse_single_variable(&list.tokens) {
          vars.push(var);
        }
      }
    }
  }
  vars
}

fn parse_single_variable(tokens: &proc_macro2::TokenStream) -> Option<Variable> {
  // variable("name", "Type", init = "value", doc = "...")
  let items: Vec<proc_macro2::TokenTree> = tokens.clone().into_iter().collect();

  let mut positional = Vec::new();
  let mut kv = std::collections::HashMap::new();

  let mut i = 0;
  while i < items.len() {
    match &items[i] {
      proc_macro2::TokenTree::Literal(lit) => {
        let s = lit.to_string();
        if s.starts_with('"') {
          positional.push(unescape_lit(lit));
        }
        i += 1;
      }
      proc_macro2::TokenTree::Ident(ident) => {
        // Check for key = "value"
        if i + 2 < items.len() {
          if let proc_macro2::TokenTree::Punct(p) = &items[i + 1] {
            if p.as_char() == '=' {
              if let proc_macro2::TokenTree::Literal(lit) = &items[i + 2] {
                kv.insert(ident.to_string(), unescape_lit(lit));
                i += 3;
                continue;
              }
            }
          }
        }
        positional.push(ident.to_string());
        i += 1;
      }
      _ => {
        i += 1;
      }
    }
  }

  // Need at least name and type
  if positional.len() < 2 {
    return None;
  }

  Some(Variable {
    name: positional[0].clone(),
    tla_type: positional[1].clone(),
    init: kv
      .get("init")
      .cloned()
      .unwrap_or_else(|| default_init(&positional[1])),
    doc: kv.get("doc").cloned(),
  })
}

/// Default initial value for a TLA+ type.
fn default_init(tla_type: &str) -> String {
  match tla_type {
    "Bool" | "BOOLEAN" => "FALSE".to_string(),
    "Nat" | "Int" => "0".to_string(),
    _ => "{}".to_string(),
  }
}

fn parse_single_property(tokens: &proc_macro2::TokenStream) -> Option<ProtocolProperty> {
  // property("name", safety|liveness, "doc", predicate = "...")
  let items: Vec<proc_macro2::TokenTree> = tokens.clone().into_iter().collect();

  let mut positional = Vec::new();
  let mut kv = std::collections::HashMap::new();

  let mut i = 0;
  while i < items.len() {
    match &items[i] {
      proc_macro2::TokenTree::Literal(lit) => {
        let s = lit.to_string();
        if s.starts_with('"') {
          positional.push(unescape_lit(lit));
        } else {
          positional.push(s);
        }
        i += 1;
      }
      proc_macro2::TokenTree::Ident(ident) => {
        // Check for key = "value"
        if i + 2 < items.len() {
          if let proc_macro2::TokenTree::Punct(p) = &items[i + 1] {
            if p.as_char() == '=' {
              if let proc_macro2::TokenTree::Literal(lit) = &items[i + 2] {
                kv.insert(ident.to_string(), unescape_lit(lit));
                i += 3;
                continue;
              }
            }
          }
        }
        positional.push(ident.to_string());
        i += 1;
      }
      _ => {
        i += 1;
      }
    }
  }

  if positional.len() >= 3 {
    Some(ProtocolProperty {
      name: positional[0].clone(),
      kind: positional[1].clone(),
      doc: positional[2..].join(", "),
      predicate: kv.get("predicate").cloned(),
    })
  } else {
    None
  }
}

/// Parse effects from transition attributes.
///
/// Supports both `effect = "var' = expr"` (single effect as string) and
/// `effect("var' = expr", "var2' = expr2")` (list form via list_args).
fn parse_effects(
  kv: &std::collections::HashMap<String, String>,
  list_args: &std::collections::HashMap<String, Vec<String>>,
) -> Vec<Effect> {
  let mut effects = Vec::new();

  // Single string form: effect = "send_window' = send_window - frame_size"
  if let Some(effect_str) = kv.get("effect") {
    if let Some(eff) = parse_effect_string(effect_str) {
      effects.push(eff);
    }
  }

  // List form: effect("send_window' = ...", "recv_window' = ...")
  if let Some(effect_list) = list_args.get("effect") {
    for s in effect_list {
      if let Some(eff) = parse_effect_string(s) {
        effects.push(eff);
      }
    }
  }

  effects
}

/// Parse an effect string like "send_window' = send_window - frame_size"
/// into an Effect { variable: "send_window", expression: "send_window - frame_size" }.
fn parse_effect_string(s: &str) -> Option<Effect> {
  // Look for "var' = expr" pattern
  let s = s.trim();
  if let Some(pos) = s.find("' =") {
    let variable = s[..pos].trim().to_string();
    let expression = s[pos + 3..].trim().to_string();
    Some(Effect {
      variable,
      expression,
    })
  } else if let Some(pos) = s.find('=') {
    // Fallback: "var = expr" (without prime)
    let variable = s[..pos].trim().trim_end_matches('\'').to_string();
    let expression = s[pos + 1..].trim().to_string();
    Some(Effect {
      variable,
      expression,
    })
  } else {
    None
  }
}

/// Extract string literal value from an expression.
fn lit_str_value(expr: &Expr) -> Option<String> {
  if let Expr::Lit(ExprLit {
    lit: Lit::Str(s), ..
  }) = expr
  {
    Some(s.value())
  } else {
    None
  }
}

/// Properly unescape a proc_macro2 string literal.
///
/// `Literal::to_string()` returns the source representation (with quotes and
/// escape sequences). This function parses it as a `syn::LitStr` to get the
/// actual string value with escapes resolved (e.g., `\\` -> `\`).
fn unescape_lit(lit: &proc_macro2::Literal) -> String {
  let s = lit.to_string();
  // Try to parse as a syn LitStr for proper unescaping.
  if let Ok(lit_str) = syn::parse_str::<syn::LitStr>(&s) {
    lit_str.value()
  } else {
    // Fallback: strip quotes manually (old behavior).
    s.trim_matches('"').to_string()
  }
}

/// Fallback KV parsing directly from tokens.
fn parse_kv_from_tokens(attr: &syn::Attribute) -> std::collections::HashMap<String, String> {
  let mut map = std::collections::HashMap::new();
  let Meta::List(list) = &attr.meta else {
    return map;
  };
  let tokens: Vec<proc_macro2::TokenTree> = list.tokens.clone().into_iter().collect();
  let mut i = 0;
  while i + 2 < tokens.len() {
    if let proc_macro2::TokenTree::Ident(key) = &tokens[i] {
      if let proc_macro2::TokenTree::Punct(p) = &tokens[i + 1] {
        if p.as_char() == '=' {
          if let proc_macro2::TokenTree::Literal(lit) = &tokens[i + 2] {
            map.insert(key.to_string(), unescape_lit(lit));
            i += 3;
            // Skip comma
            if i < tokens.len() {
              if let proc_macro2::TokenTree::Punct(p) = &tokens[i] {
                if p.as_char() == ',' {
                  i += 1;
                }
              }
            }
            continue;
          }
        }
      }
    }
    i += 1;
  }
  map
}

/// Parse a comma-separated list of string literals from a token stream.
fn parse_string_list_from_tokens(tokens: &proc_macro2::TokenStream) -> Vec<String> {
  let mut result = Vec::new();
  for tt in tokens.clone() {
    if let proc_macro2::TokenTree::Literal(lit) = tt {
      let s = lit.to_string();
      if s.starts_with('"') {
        result.push(unescape_lit(&lit));
      }
    }
  }
  result
}

fn is_state_or_chronicle_state(attr: &syn::Attribute) -> bool {
  let path = attr.path();
  if path.is_ident("state") {
    return true;
  }
  let segments: Vec<_> = path.segments.iter().collect();
  segments.len() == 2 && segments[0].ident == "chronicle" && segments[1].ident == "state"
}

// ---------------------------------------------------------------------------
// #[state(...)] parsing
// ---------------------------------------------------------------------------

struct ParsedStateAttr {
  initial: bool,
  initial_when: Option<String>,
  terminal: bool,
  transitions: Vec<ParsedTransitionTo>,
}

struct ParsedTransitionTo {
  target: String,
  guard: Option<String>,
  predicate: Option<String>,
  effects: Vec<Effect>,
  fairness: Option<String>,
}

fn parse_state_attr(attr: &syn::Attribute) -> ParsedStateAttr {
  let mut result = ParsedStateAttr {
    initial: false,
    initial_when: None,
    terminal: false,
    transitions: Vec::new(),
  };

  let Meta::List(list) = &attr.meta else {
    return result;
  };

  // Parse the token stream manually to handle mixed syntax:
  //   initial, initial(when = "..."), terminal,
  //   to("Target"), to("Target", when = "...", predicate = "...", effect = "...", fairness = "...")
  let tokens: Vec<proc_macro2::TokenTree> = list.tokens.clone().into_iter().collect();
  let mut i = 0;

  while i < tokens.len() {
    match &tokens[i] {
      proc_macro2::TokenTree::Ident(ident) => {
        let name = ident.to_string();
        match name.as_str() {
          "initial" => {
            // Check for initial(when = "...")
            if i + 1 < tokens.len() {
              if let proc_macro2::TokenTree::Group(group) = &tokens[i + 1] {
                let inner = parse_kv_from_token_stream(&group.stream());
                result.initial = true;
                result.initial_when = inner.get("when").cloned();
                i += 2;
                continue;
              }
            }
            result.initial = true;
            i += 1;
          }
          "terminal" => {
            result.terminal = true;
            i += 1;
          }
          "to" => {
            // to("Target") or to("Target", when = "guard", predicate = "...", ...)
            if i + 1 < tokens.len() {
              if let proc_macro2::TokenTree::Group(group) = &tokens[i + 1] {
                let parsed_to = parse_to_args(&group.stream());
                if let Some(t) = parsed_to {
                  result.transitions.push(t);
                }
                i += 2;
                continue;
              }
            }
            i += 1;
          }
          "doc" => {
            // doc = "..." — skip
            i += 1;
            if i < tokens.len() {
              if let proc_macro2::TokenTree::Punct(p) = &tokens[i] {
                if p.as_char() == '=' {
                  i += 1; // skip =
                  if i < tokens.len() {
                    i += 1; // skip value
                  }
                }
              }
            }
          }
          _ => {
            i += 1;
          }
        }
      }
      proc_macro2::TokenTree::Punct(_) => {
        i += 1; // skip commas
      }
      _ => {
        i += 1;
      }
    }
  }

  result
}

fn parse_to_args(tokens: &proc_macro2::TokenStream) -> Option<ParsedTransitionTo> {
  let items: Vec<proc_macro2::TokenTree> = tokens.clone().into_iter().collect();
  let mut target = None;
  let mut guard = None;
  let mut predicate = None;
  let mut fairness = None;
  let mut effects = Vec::new();

  let mut i = 0;
  while i < items.len() {
    match &items[i] {
      proc_macro2::TokenTree::Literal(lit) => {
        let s = lit.to_string();
        if s.starts_with('"') && target.is_none() {
          target = Some(unescape_lit(lit));
        }
        i += 1;
      }
      proc_macro2::TokenTree::Ident(ident) => {
        let key = ident.to_string();
        if i + 2 < items.len() {
          if let proc_macro2::TokenTree::Punct(p) = &items[i + 1] {
            if p.as_char() == '=' {
              if let proc_macro2::TokenTree::Literal(lit) = &items[i + 2] {
                let s = unescape_lit(lit);
                match key.as_str() {
                  "when" => guard = Some(s),
                  "predicate" => predicate = Some(s),
                  "fairness" => fairness = Some(s),
                  "effect" => {
                    if let Some(eff) = parse_effect_string(&s) {
                      effects.push(eff);
                    }
                  }
                  _ => {}
                }
                i += 3;
                continue;
              }
            }
          }
        }
        i += 1;
      }
      _ => {
        i += 1;
      }
    }
  }

  target.map(|t| ParsedTransitionTo {
    target: t,
    guard,
    predicate,
    effects,
    fairness,
  })
}

fn parse_kv_from_token_stream(
  tokens: &proc_macro2::TokenStream,
) -> std::collections::HashMap<String, String> {
  let mut map = std::collections::HashMap::new();
  let items: Vec<proc_macro2::TokenTree> = tokens.clone().into_iter().collect();
  let mut i = 0;
  while i + 2 < items.len() {
    if let proc_macro2::TokenTree::Ident(key) = &items[i] {
      if let proc_macro2::TokenTree::Punct(p) = &items[i + 1] {
        if p.as_char() == '=' {
          if let proc_macro2::TokenTree::Literal(lit) = &items[i + 2] {
            map.insert(key.to_string(), unescape_lit(lit));
            i += 3;
            continue;
          }
        }
      }
    }
    i += 1;
  }
  map
}

/// Extract doc comments from attributes.
fn extract_doc_comment(attrs: &[syn::Attribute]) -> Option<String> {
  let docs: Vec<String> = attrs
    .iter()
    .filter_map(|attr| {
      if !attr.path().is_ident("doc") {
        return None;
      }
      if let Meta::NameValue(MetaNameValue { value, .. }) = &attr.meta {
        lit_str_value(value)
      } else {
        None
      }
    })
    .collect();

  if docs.is_empty() {
    None
  } else {
    Some(docs.join("\n").trim().to_string())
  }
}

/// Extract field names from an enum variant.
fn extract_variant_fields(variant: &syn::Variant) -> Vec<String> {
  match &variant.fields {
    syn::Fields::Named(fields) => fields
      .named
      .iter()
      .filter_map(|f| {
        let name = f.ident.as_ref()?.to_string();
        let ty = type_to_string(&f.ty);
        Some(format!("{name}: {ty}"))
      })
      .collect(),
    syn::Fields::Unnamed(fields) => fields
      .unnamed
      .iter()
      .enumerate()
      .map(|(i, f)| format!("_{i}: {}", type_to_string(&f.ty)))
      .collect(),
    syn::Fields::Unit => Vec::new(),
  }
}

/// Best-effort type-to-string conversion.
fn type_to_string(ty: &syn::Type) -> String {
  use quote::ToTokens;
  ty.to_token_stream().to_string()
}

/// Convert an ImplItemFn to a pseudo ItemFn for uniform extraction.
fn method_to_item_fn(method: &syn::ImplItemFn) -> syn::ItemFn {
  syn::ItemFn {
    attrs: method.attrs.clone(),
    vis: method.vis.clone(),
    sig: method.sig.clone(),
    block: Box::new(method.block.clone()),
  }
}

/// Link loose transitions, invariants, steps, and compositions to their parents.
pub fn link_annotations(
  machines: &mut Vec<Machine>,
  protocols: &mut Vec<Protocol>,
  transitions: Vec<AnnotatedTransition>,
  invariants: Vec<AnnotatedInvariant>,
  steps: Vec<AnnotatedStep>,
) {
  for t in transitions {
    if let Some(m) = machines.iter_mut().find(|m| m.name == t.machine) {
      m.transitions.push(t.transition);
    }
  }
  for inv in invariants {
    if let Some(m) = machines.iter_mut().find(|m| m.name == inv.machine) {
      m.invariants.push(inv.invariant);
    }
  }
  for s in steps {
    if let Some(p) = protocols.iter_mut().find(|p| p.name == s.protocol) {
      p.steps.push(s.step);
    }
  }
}
