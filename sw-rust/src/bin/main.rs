////////////////////////////////////////////////////////////////////////////////
// File       : main.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Default bare-metal Rust application for SARV.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Your program. Run it with `cargo run --release`.
#![no_std]
#![no_main]

use sarv::println;

sarv::entry!(main);

fn main() -> ! {
    println!("Hello from Rust on SARV!");
    sarv::exit()
}
