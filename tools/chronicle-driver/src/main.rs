#![feature(rustc_private)]
#![feature(box_patterns)]

extern crate rustc_abi;
extern crate rustc_data_structures;
extern crate rustc_driver;
extern crate rustc_hir;
extern crate rustc_interface;
extern crate rustc_middle;
extern crate rustc_session;
extern crate rustc_span;

mod analysis;
mod callbacks;
mod emit_concurrent_tla;
mod model;
mod protocol_config;

use callbacks::ChronicleCallbacks;

fn main() {
    // Initialize ICE hook (prints nice backtraces on internal compiler errors).
    rustc_driver::install_ice_hook(
        "https://github.com/user/chronicle-driver/issues",
        |_| (),
    );

    // Build the argument list.
    //
    // When invoked as RUSTC_WORKSPACE_WRAPPER, cargo passes:
    //   chronicle-driver rustc <args...>
    // We need to strip the leading `rustc` argument.
    let mut args: Vec<String> = std::env::args().collect();

    // Strip the rustc path from argv[1] if present (RUSTC_WORKSPACE_WRAPPER mode).
    // Cargo passes: `chronicle-driver /path/to/rustc <args...>`
    // We detect this by checking if argv[1]'s filename stem is "rustc".
    if args.len() > 1 {
        let arg1 = std::path::Path::new(&args[1]);
        if arg1.file_stem().and_then(|s| s.to_str()) == Some("rustc") {
            args.remove(1);
        }
    }

    // Detect and inject sysroot if not already present.
    if !args.iter().any(|a| a == "--sysroot") {
        let sysroot = detect_sysroot();
        args.push("--sysroot".to_string());
        args.push(sysroot);
    }

    // Decide whether to run analysis or act as plain rustc.
    // Only analyze workspace crates (CARGO_PRIMARY_PACKAGE is set by cargo for the
    // crate being built when using RUSTC_WORKSPACE_WRAPPER).
    let is_primary = std::env::var("CARGO_PRIMARY_PACKAGE").is_ok();

    if is_primary {
        let mut callbacks = ChronicleCallbacks;
        rustc_driver::run_compiler(&args, &mut callbacks);
    } else {
        // Non-primary crate: just run normal compilation with no extra analysis.
        let mut callbacks = rustc_driver::TimePassesCallbacks::default();
        rustc_driver::run_compiler(&args, &mut callbacks);
    }
}

/// Detect the sysroot for the current rustc.
fn detect_sysroot() -> String {
    // First check SYSROOT env var.
    if let Ok(sysroot) = std::env::var("SYSROOT") {
        return sysroot;
    }

    // Fall back to asking rustc.
    let output = std::process::Command::new("rustc")
        .args(["--print", "sysroot"])
        .output()
        .expect("failed to run `rustc --print sysroot`");

    String::from_utf8(output.stdout)
        .expect("non-utf8 sysroot")
        .trim()
        .to_string()
}
