////////////////////////////////////////////////////////////////////////////////
// File       : clint.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   CLINT machine-timer access and cycle-delay utilities.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! CLINT machine timer (hw/models/Clint/clint.v). `mtime` counts clock cycles.

const MTIMECMP: *mut u32 = 0xfff4_4000 as *mut u32;
const MTIME: *const u32 = 0xfff4_bff8 as *const u32;

pub fn mtime() -> u64 {
    loop {
        // SAFETY: fixed CLINT registers, reads have no side effects.
        let (hi, lo, again) = unsafe {
            (
                MTIME.add(1).read_volatile(),
                MTIME.read_volatile(),
                MTIME.add(1).read_volatile(),
            )
        };
        if hi == again {
            return ((hi as u64) << 32) | lo as u64;
        }
    }
}

/// The timer interrupt is pending while `mtime >= mtimecmp`.
pub fn set_mtimecmp(value: u64) {
    // SAFETY: fixed CLINT registers. The high word is first set to the maximum
    // so no spurious interrupt fires between the two 32-bit writes.
    unsafe {
        MTIMECMP.add(1).write_volatile(u32::MAX);
        MTIMECMP.write_volatile(value as u32);
        MTIMECMP.add(1).write_volatile((value >> 32) as u32);
    }
}

/// Busy-wait for a number of clock cycles.
pub fn delay_cycles(cycles: u64) {
    let start = mtime();
    while mtime() - start < cycles {}
}
