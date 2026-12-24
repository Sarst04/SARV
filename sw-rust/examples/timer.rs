////////////////////////////////////////////////////////////////////////////////
// File       : timer.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Example using the machine-timer interrupt.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Periodic machine-timer interrupt.
#![no_std]
#![no_main]

use core::cell::Cell;
use sarv::interrupt::{self, Interrupt, Mutex};
use sarv::{clint, println};

sarv::entry!(main);
sarv::interrupt!(MachineTimer, on_tick);

const PERIOD: u64 = 10_000; // clock cycles
static TICKS: Mutex<Cell<u32>> = Mutex::new(Cell::new(0));

fn on_tick() {
    clint::set_mtimecmp(clint::mtime() + PERIOD);
    interrupt::free(|cs| {
        let ticks = TICKS.borrow(cs);
        ticks.set(ticks.get() + 1);
    });
}

fn main() -> ! {
    clint::set_mtimecmp(clint::mtime() + PERIOD);
    interrupt::unmask(Interrupt::MachineTimer);
    // SAFETY: not inside a critical section.
    unsafe { interrupt::enable() };

    let mut seen = 0;
    while seen < 5 {
        sarv::wfi();
        let now = interrupt::free(|cs| TICKS.borrow(cs).get());
        if now != seen {
            seen = now;
            println!("tick {seen} at cycle {}", clint::mtime());
        }
    }
    sarv::exit()
}
