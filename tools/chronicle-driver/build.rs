fn main() {
    // Get the sysroot lib directory so we can set rpath for librustc_driver.so.
    let output = std::process::Command::new("rustc")
        .args(["--print", "target-libdir"])
        .output()
        .expect("failed to run `rustc --print target-libdir`");
    let target_libdir = String::from_utf8(output.stdout)
        .expect("non-utf8 target-libdir")
        .trim()
        .to_string();

    // target-libdir is e.g. <sysroot>/lib/rustlib/x86_64-unknown-linux-gnu/lib
    // librustc_driver.so lives there AND in <sysroot>/lib/
    // libLLVM*.so lives in <sysroot>/lib/
    let target_libdir_path = std::path::Path::new(&target_libdir);
    let sysroot_lib = target_libdir_path
        .parent() // .../lib/rustlib/x86_64-unknown-linux-gnu
        .and_then(|p| p.parent()) // .../lib/rustlib
        .and_then(|p| p.parent()) // .../lib
        .expect("target-libdir has unexpected structure");

    // Add library search paths so the linker can find libLLVM and librustc_driver.
    println!(
        "cargo:rustc-link-search=native={}",
        sysroot_lib.display()
    );
    println!("cargo:rustc-link-search=native={}", target_libdir);

    // Set rpath so the binary finds shared libraries at runtime.
    println!(
        "cargo:rustc-link-arg=-Wl,-rpath,{}",
        sysroot_lib.display()
    );
    println!(
        "cargo:rustc-link-arg=-Wl,-rpath,{}",
        target_libdir
    );
}
