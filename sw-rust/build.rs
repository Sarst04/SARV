////////////////////////////////////////////////////////////////////////////////
// File       : build.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Cargo build script that configures the SARV linker script.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

use std::{env, fs, path::PathBuf};

fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    fs::copy("sarv.ld", out.join("sarv.ld")).unwrap();
    println!("cargo:rustc-link-search={}", out.display());
    println!("cargo:rustc-link-arg=-Tsarv.ld");
    println!("cargo:rerun-if-changed=sarv.ld");
}
