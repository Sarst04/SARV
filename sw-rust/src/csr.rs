////////////////////////////////////////////////////////////////////////////////
// File       : csr.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   RISC-V control and status register accessors.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Control and status registers.

use core::arch::asm;

macro_rules! read_csr {
    ($(#[$doc:meta])* $name:ident, $csr:literal) => {
        $(#[$doc])*
        #[inline]
        pub fn $name() -> usize {
            let v: usize;
            // SAFETY: reading this CSR has no side effects.
            unsafe { asm!(concat!("csrr {0}, ", $csr), out(reg) v) }
            v
        }
    };
}

read_csr!(mcause, "mcause");
read_csr!(mepc, "mepc");
read_csr!(mtval, "mtval");
read_csr!(mstatus, "mstatus");
read_csr!(mhartid, "mhartid");

macro_rules! read_csr64 {
    ($(#[$doc:meta])* $name:ident, $lo:literal, $hi:literal) => {
        $(#[$doc])*
        #[inline]
        pub fn $name() -> u64 {
            loop {
                let (hi, lo, again): (u32, u32, u32);
                // SAFETY: reading counters has no side effects.
                unsafe {
                    asm!(
                        concat!("csrr {0}, ", $hi),
                        concat!("csrr {1}, ", $lo),
                        concat!("csrr {2}, ", $hi),
                        out(reg) hi, out(reg) lo, out(reg) again,
                    )
                }
                if hi == again {
                    return ((hi as u64) << 32) | lo as u64;
                }
            }
        }
    };
}

read_csr64!(
    /// Clock cycles since reset.
    mcycle, "mcycle", "mcycleh"
);
read_csr64!(
    /// Retired instructions since reset.
    minstret, "minstret", "minstreth"
);
