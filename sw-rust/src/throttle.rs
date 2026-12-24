////////////////////////////////////////////////////////////////////////////////
// File       : throttle.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Control of SARV's custom execution-throttling CSRs.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! SARV execution throttling (custom CSRs mcpirate 0x7C0 and mcpictrl 0x7C4).
//! See docs/clock_throttling.md.

use core::arch::asm;

/// Fraction of cycles stalled, in 24ths. A 100 % stall (rate 15) is left out
/// on purpose: it would stop the core for good.
#[derive(Clone, Copy)]
pub enum Stall {
    None = 0,
    S1 = 1,
    S2 = 2,
    S3 = 3,
    S4 = 4,
    S6 = 5,
    S8 = 6,
    S12 = 7,
    S16 = 9,
    S18 = 10,
    S20 = 11,
    S21 = 12,
    S22 = 13,
    S23 = 14,
}

/// Throttling applies at this privilege level and below.
#[derive(Clone, Copy)]
pub enum UpTo {
    User = 0,
    Supervisor = 1,
    Machine = 3,
}

pub fn set(stall: Stall, up_to: UpTo) {
    // SAFETY: these CSRs only change execution speed.
    unsafe {
        asm!("csrw 0x7C0, {0}", in(reg) stall as usize);
        asm!("csrw 0x7C4, {0}", in(reg) ((up_to as usize) << 1) | 1);
    }
}

pub fn off() {
    // SAFETY: clears the enable bit.
    unsafe { asm!("csrwi 0x7C4, 0") }
}
