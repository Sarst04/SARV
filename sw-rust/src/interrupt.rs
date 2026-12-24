////////////////////////////////////////////////////////////////////////////////
// File       : interrupt.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Machine-mode interrupt control, critical sections, and mutex.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Machine-mode interrupt control and critical sections.

use core::arch::asm;
use core::marker::PhantomData;

/// Interrupt sources; the value is the bit number in `mie`.
#[derive(Clone, Copy)]
pub enum Interrupt {
    SupervisorSoft = 1,
    MachineSoft = 3,
    SupervisorTimer = 5,
    MachineTimer = 7,
    SupervisorExternal = 9,
    MachineExternal = 11,
}

/// Enable one source in `mie`.
pub fn unmask(irq: Interrupt) {
    // SAFETY: nothing is taken until `enable` sets mstatus.MIE.
    unsafe { asm!("csrs mie, {0}", in(reg) 1usize << irq as usize) }
}

/// Disable one source in `mie`.
pub fn mask(irq: Interrupt) {
    // SAFETY: disabling a source cannot break memory safety.
    unsafe { asm!("csrc mie, {0}", in(reg) 1usize << irq as usize) }
}

/// Globally enable interrupts.
///
/// # Safety
/// Must not be called inside a critical section.
pub unsafe fn enable() {
    asm!("csrsi mstatus, 8")
}

/// Globally disable interrupts.
pub fn disable() {
    // SAFETY: disabling interrupts cannot break memory safety.
    unsafe { asm!("csrci mstatus, 8") }
}

/// Proof that interrupts are disabled.
pub struct CriticalSection<'a>(PhantomData<&'a *mut ()>);

/// Run `f` with interrupts disabled, then restore the previous state.
pub fn free<R>(f: impl FnOnce(CriticalSection<'_>) -> R) -> R {
    let old: usize;
    // SAFETY: atomically reads mstatus and clears MIE.
    unsafe { asm!("csrrci {0}, mstatus, 8", out(reg) old) }
    let result = f(CriticalSection(PhantomData));
    if old & 8 != 0 {
        // SAFETY: interrupts were enabled when we entered.
        unsafe { enable() }
    }
    result
}

/// Data shared between `main` and interrupt handlers (single hart).
/// Use `Mutex<Cell<T>>` or `Mutex<RefCell<T>>` to mutate it.
pub struct Mutex<T>(T);

impl<T> Mutex<T> {
    pub const fn new(value: T) -> Self {
        Mutex(value)
    }

    pub fn borrow<'a>(&'a self, _cs: CriticalSection<'a>) -> &'a T {
        &self.0
    }
}

// SAFETY: access requires a critical section, and SARV here is single-hart.
unsafe impl<T: Send> Sync for Mutex<T> {}
