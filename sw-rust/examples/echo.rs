////////////////////////////////////////////////////////////////////////////////
// File       : echo.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   UART line-input and echo example.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! UART input. Run: `cargo run --release --example echo`, type a line, then "quit".
#![no_std]
#![no_main]

use sarv::{println, uart};

sarv::entry!(main);

fn main() -> ! {
    let mut buf = [0u8; 64];
    println!("type something (\"quit\" to stop)");
    loop {
        let line = uart::read_line(&mut buf);
        if line == b"quit" {
            sarv::exit()
        }
        println!("you typed: {}", core::str::from_utf8(line).unwrap_or("<not UTF-8>"));
    }
}
