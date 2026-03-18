//! chronicle-extract: Extract formal models from annotated Rust source code.
//!
//! Walks Rust source files, finds `#[chronicle::*]` annotations, builds an IR,
//! and emits TLA+, JSON, and/or Graphviz DOT output.
//!
//! Usage:
//!   chronicle-extract [--tla] [--json] [--dot] [--out DIR] <path>...

mod emit_dot;
mod emit_json;
mod emit_tla;
mod parse;

use chronicle::ir::ModelSet;
use std::path::{Path, PathBuf};

fn main() {
  let args: Vec<String> = std::env::args().skip(1).collect();

  let mut emit_tla_flag = false;
  let mut emit_json_flag = false;
  let mut emit_dot_flag = false;
  let mut out_dir: Option<PathBuf> = None;
  let mut paths: Vec<PathBuf> = Vec::new();

  let mut i = 0;
  while i < args.len() {
    match args[i].as_str() {
      "--tla" => emit_tla_flag = true,
      "--json" => emit_json_flag = true,
      "--dot" => emit_dot_flag = true,
      "--out" => {
        i += 1;
        if i < args.len() {
          out_dir = Some(PathBuf::from(&args[i]));
        }
      }
      "--all" => {
        emit_tla_flag = true;
        emit_json_flag = true;
        emit_dot_flag = true;
      }
      "--help" | "-h" => {
        print_usage();
        return;
      }
      arg => {
        paths.push(PathBuf::from(arg));
      }
    }
    i += 1;
  }

  // Default: emit all formats
  if !emit_tla_flag && !emit_json_flag && !emit_dot_flag {
    emit_tla_flag = true;
    emit_json_flag = true;
    emit_dot_flag = true;
  }

  if paths.is_empty() {
    eprintln!("Error: no paths specified. Use --help for usage.");
    std::process::exit(1);
  }

  let out_dir = out_dir.unwrap_or_else(|| PathBuf::from("chronicle-out"));

  // Collect all .rs files
  let mut rs_files: Vec<PathBuf> = Vec::new();
  for path in &paths {
    collect_rs_files(path, &mut rs_files);
  }

  eprintln!("Scanning {} Rust files...", rs_files.len());

  // Extract annotations from all files
  let mut all_machines = Vec::new();
  let mut all_protocols = Vec::new();
  let mut all_transitions = Vec::new();
  let mut all_invariants = Vec::new();
  let mut all_steps = Vec::new();
  let mut all_compositions = Vec::new();

  // Try to find workspace root for relative paths
  let workspace_root = find_workspace_root().unwrap_or_else(|| std::env::current_dir().unwrap());

  for file_path in &rs_files {
    let Ok(source) = std::fs::read_to_string(file_path) else {
      continue;
    };

    let rel_path = file_path.strip_prefix(&workspace_root)
      .unwrap_or(file_path)
      .to_string_lossy()
      .to_string();

    let (machines, protocols, transitions, invariants, steps, compositions) =
      parse::extract_file(&source, &rel_path);

    all_machines.extend(machines);
    all_protocols.extend(protocols);
    all_transitions.extend(transitions);
    all_invariants.extend(invariants);
    all_steps.extend(steps);
    all_compositions.extend(compositions);
  }

  // Link loose annotations to their parent machines/protocols
  parse::link_annotations(
    &mut all_machines,
    &mut all_protocols,
    all_transitions,
    all_invariants,
    all_steps,
  );

  let model_set = ModelSet {
    machines: all_machines,
    protocols: all_protocols,
    compositions: all_compositions,
  };

  let machine_count = model_set.machines.len();
  let protocol_count = model_set.protocols.len();
  let composition_count = model_set.compositions.len();
  let transition_count: usize = model_set.machines.iter().map(|m| m.transitions.len()).sum();
  let state_count: usize = model_set.machines.iter().map(|m| m.states.len()).sum();
  let variable_count: usize = model_set.machines.iter().map(|m| m.variables.len()).sum::<usize>()
    + model_set.protocols.iter().map(|p| p.variables.len()).sum::<usize>();
  let invariant_count: usize = model_set.machines.iter().map(|m| m.invariants.len()).sum();

  eprintln!("Found {} machines ({} states, {} transitions, {} variables, {} invariants), {} protocols, {} compositions",
    machine_count, state_count, transition_count, variable_count, invariant_count, protocol_count, composition_count);

  if machine_count == 0 && protocol_count == 0 {
    eprintln!("No chronicle annotations found.");
    return;
  }

  // Create output directory
  std::fs::create_dir_all(&out_dir).unwrap_or_else(|e| {
    eprintln!("Error creating output directory: {e}");
    std::process::exit(1);
  });

  // Emit JSON
  if emit_json_flag {
    let json = emit_json::emit(&model_set);
    let json_path = out_dir.join("models.json");
    std::fs::write(&json_path, &json).unwrap();
    eprintln!("  JSON: {}", json_path.display());
  }

  // Emit TLA+
  if emit_tla_flag {
    let tla_dir = out_dir.join("tla");
    std::fs::create_dir_all(&tla_dir).unwrap();

    for machine in &model_set.machines {
      let tla = emit_tla::emit_machine(machine);
      let cfg = emit_tla::emit_machine_cfg(machine);
      let base_name = to_pascal_case(&machine.name);
      let tla_path = tla_dir.join(format!("{base_name}.tla"));
      let cfg_path = tla_dir.join(format!("{base_name}.cfg"));
      std::fs::write(&tla_path, &tla).unwrap();
      std::fs::write(&cfg_path, &cfg).unwrap();
      eprintln!("  TLA+: {}", tla_path.display());
    }

    for protocol in &model_set.protocols {
      let tla = emit_tla::emit_protocol(protocol);
      let cfg = emit_tla::emit_protocol_cfg(protocol);
      let base_name = to_pascal_case(&protocol.name);
      let tla_path = tla_dir.join(format!("{base_name}.tla"));
      let cfg_path = tla_dir.join(format!("{base_name}.cfg"));
      std::fs::write(&tla_path, &tla).unwrap();
      std::fs::write(&cfg_path, &cfg).unwrap();
      eprintln!("  TLA+: {}", tla_path.display());
    }

    for composition in &model_set.compositions {
      let tla = emit_tla::emit_composition(composition, &model_set);
      let cfg = emit_tla::emit_composition_cfg(composition);
      let base_name = to_pascal_case(&composition.name);
      let tla_path = tla_dir.join(format!("{base_name}.tla"));
      let cfg_path = tla_dir.join(format!("{base_name}.cfg"));
      std::fs::write(&tla_path, &tla).unwrap();
      std::fs::write(&cfg_path, &cfg).unwrap();
      eprintln!("  TLA+: {}", tla_path.display());
    }
  }

  // Emit DOT
  if emit_dot_flag {
    let dot_dir = out_dir.join("dot");
    std::fs::create_dir_all(&dot_dir).unwrap();

    for machine in &model_set.machines {
      let dot = emit_dot::emit_machine(machine);
      let filename = format!("{}.dot", machine.name);
      let dot_path = dot_dir.join(&filename);
      std::fs::write(&dot_path, &dot).unwrap();
      eprintln!("  DOT:  {}", dot_path.display());
    }
  }

  eprintln!("Done.");
}

/// Recursively collect `.rs` files under a path.
fn collect_rs_files(path: &Path, out: &mut Vec<PathBuf>) {
  if path.is_file() {
    if path.extension().is_some_and(|ext| ext == "rs") {
      out.push(path.to_path_buf());
    }
    return;
  }

  if path.is_dir() {
    // Skip target/ and hidden directories
    let dir_name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
    if dir_name == "target" || dir_name.starts_with('.') {
      return;
    }

    let Ok(entries) = std::fs::read_dir(path) else {
      return;
    };

    for entry in entries.flatten() {
      collect_rs_files(&entry.path(), out);
    }
  }
}

/// Find the workspace root by looking for Cargo.toml with [workspace].
fn find_workspace_root() -> Option<PathBuf> {
  let mut dir = std::env::current_dir().ok()?;
  loop {
    let toml = dir.join("Cargo.toml");
    if toml.exists() {
      if let Ok(content) = std::fs::read_to_string(&toml) {
        if content.contains("[workspace]") {
          return Some(dir);
        }
      }
    }
    if !dir.pop() {
      return None;
    }
  }
}

fn to_pascal_case(s: &str) -> String {
  s.split('_')
    .map(|part| {
      let mut chars = part.chars();
      match chars.next() {
        None => String::new(),
        Some(c) => c.to_uppercase().to_string() + &chars.as_str(),
      }
    })
    .collect()
}

fn print_usage() {
  eprintln!("chronicle-extract: Extract formal models from annotated Rust source code");
  eprintln!();
  eprintln!("USAGE:");
  eprintln!("  chronicle-extract [OPTIONS] <path>...");
  eprintln!();
  eprintln!("OPTIONS:");
  eprintln!("  --tla         Emit TLA+ specifications");
  eprintln!("  --json        Emit JSON intermediate representation");
  eprintln!("  --dot         Emit Graphviz DOT diagrams");
  eprintln!("  --all         Emit all formats (default if none specified)");
  eprintln!("  --out DIR     Output directory (default: chronicle-out/)");
  eprintln!("  --help, -h    Show this help");
  eprintln!();
  eprintln!("EXAMPLES:");
  eprintln!("  chronicle-extract --all crates/httpe crates/transport");
  eprintln!("  chronicle-extract --json --out /tmp/models crates/");
}
