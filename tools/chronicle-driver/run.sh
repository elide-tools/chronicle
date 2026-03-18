#!/bin/bash
# Build and run chronicle-driver on workspace crates
cd "$(dirname "$0")/../.."
cargo build --manifest-path tools/chronicle-driver/Cargo.toml 2>&1
RUSTC_WORKSPACE_WRAPPER="$(pwd)/tools/chronicle-driver/target/debug/chronicle-driver" \
  cargo check -p httpe -p transport "$@" 2>&1
