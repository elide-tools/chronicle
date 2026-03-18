//! Graphviz DOT emitter for state machine visualization.

use chronicle::ir::*;
use std::fmt::Write;

/// Emit a DOT digraph for a state machine.
pub fn emit_machine(machine: &Machine) -> String {
  let mut out = String::new();

  writeln!(out, "digraph {} {{", sanitize_dot_id(&machine.name)).unwrap();
  writeln!(out, "  rankdir=TB;").unwrap();
  writeln!(out, "  node [shape=box, style=rounded, fontname=\"Helvetica\"];").unwrap();
  writeln!(out, "  edge [fontname=\"Helvetica\", fontsize=10];").unwrap();
  if let Some(doc) = &machine.doc {
    writeln!(out, "  label=\"{doc}\";").unwrap();
    writeln!(out, "  labelloc=t;").unwrap();
    writeln!(out, "  fontsize=14;").unwrap();
  }
  writeln!(out).unwrap();

  // Invisible start node for initial states
  writeln!(out, "  __start [shape=point, width=0.2, height=0.2];").unwrap();

  // State nodes
  for state in &machine.states {
    let mut attrs = Vec::new();

    if state.terminal {
      attrs.push("shape=doublecircle".to_string());
      attrs.push("style=\"rounded,bold\"".to_string());
    } else if state.initial {
      attrs.push("style=\"rounded,filled\"".to_string());
      attrs.push("fillcolor=\"#e8f4e8\"".to_string());
    }

    let label = if state.fields.is_empty() {
      state.name.clone()
    } else {
      let fields_str = state.fields.iter()
        .take(4) // limit for readability
        .map(|f| f.as_str())
        .collect::<Vec<_>>()
        .join("\\n");
      let ellipsis = if state.fields.len() > 4 { "\\n..." } else { "" };
      format!("{}\\n---\\n{}{}", state.name, fields_str, ellipsis)
    };
    attrs.push(format!("label=\"{label}\""));

    writeln!(out, "  {} [{}];",
      sanitize_dot_id(&state.name),
      attrs.join(", "),
    ).unwrap();

    // Edge from start to initial states
    if state.initial {
      let edge_label = state.initial_when.as_deref().unwrap_or("");
      if edge_label.is_empty() {
        writeln!(out, "  __start -> {};", sanitize_dot_id(&state.name)).unwrap();
      } else {
        writeln!(out, "  __start -> {} [label=\"{edge_label}\"];",
          sanitize_dot_id(&state.name)).unwrap();
      }
    }
  }
  writeln!(out).unwrap();

  // Transition edges
  for t in &machine.transitions {
    let mut attrs = Vec::new();

    let label_parts: Vec<&str> = [
      t.guard.as_deref(),
      t.function.as_deref(),
    ].into_iter().flatten().collect();

    if !label_parts.is_empty() {
      attrs.push(format!("label=\"{}\"", label_parts.join("\\n")));
    }

    if attrs.is_empty() {
      writeln!(out, "  {} -> {};",
        sanitize_dot_id(&t.from),
        sanitize_dot_id(&t.to),
      ).unwrap();
    } else {
      writeln!(out, "  {} -> {} [{}];",
        sanitize_dot_id(&t.from),
        sanitize_dot_id(&t.to),
        attrs.join(", "),
      ).unwrap();
    }
  }

  writeln!(out, "}}").unwrap();
  out
}

fn sanitize_dot_id(s: &str) -> String {
  s.replace(|c: char| !c.is_alphanumeric() && c != '_', "_")
}
