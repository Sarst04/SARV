////////////////////////////////////////////////////////////////////////////////
// File       : lib.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Bare-metal Rust runtime and hardware abstraction layer for SARV.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Runtime and HAL for bare-metal Rust on SARV.
//!
//! A program looks like this:
//!
//! ```ignore
//! #![no_std]
//! #![no_main]
//! use sarv::println;
//!
//! sarv::entry!(main);
//!
//! fn main() -> ! {
//!     println!("hello");
//!     sarv::exit()
//! }
//! ```
#![no_std]

#[cfg(feature = "alloc")]
pub mod heap;

pub mod clint;
pub mod csr;
pub mod interrupt;
pub mod rt;
pub mod throttle;
pub mod uart;

pub use rt::TrapFrame;

/// Address whose write ends the simulation (see hw/tb/tb.v).
const SIM_END: *mut u32 = 0x2000_0000 as *mut u32;

/// Stop the simulation. On hardware without this register it just loops.
pub fn exit() -> ! {
    interrupt::disable();
    loop {
        // SAFETY: fixed, write-only simulation control address.
        unsafe { SIM_END.write_volatile(1) }
    }
}

/// Sleep until an interrupt is pending.
#[inline]
pub fn wfi() {
    // SAFETY: `wfi` has no effect on memory or registers.
    unsafe { core::arch::asm!("wfi") }
}

/// Declare the program entry point. The function must have type `fn() -> !`.
#[macro_export]
macro_rules! entry {
    ($path:path) => {
        #[export_name = "main"]
        pub extern "C" fn __sarv_main() -> ! {
            let f: fn() -> ! = $path;
            f()
        }
    };
}

#[panic_handler]
fn panic(info: &core::panic::PanicInfo) -> ! {
    interrupt::disable();
    println!("\nPANIC: {}", info);
    exit()
}
