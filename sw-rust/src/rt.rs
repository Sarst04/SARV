////////////////////////////////////////////////////////////////////////////////
// File       : rt.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Reset sequence, trap entry, and trap dispatch.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Reset code, trap entry and trap dispatch.

use core::arch::global_asm;

// Reset: set gp/sp/mtvec, copy .data, clear .bss, call main.
// Interrupts stay disabled until the program enables them.
global_asm!(
    r#"
    .section .init.reset, "ax"
    .globl _start
_start:
    .option push
    .option norelax
    la      gp, __global_pointer$
    .option pop
    la      sp, _stack_top
    la      t0, _trap_entry
    csrw    mtvec, t0

    la      a0, _data_load
    la      a1, _data_start
    la      a2, _data_end
1:  bgeu    a1, a2, 2f
    lw      t0, 0(a0)
    sw      t0, 0(a1)
    addi    a0, a0, 4
    addi    a1, a1, 4
    j       1b

2:  la      a1, _bss_start
    la      a2, _bss_end
3:  bgeu    a1, a2, 4f
    sw      zero, 0(a1)
    addi    a1, a1, 4
    j       3b

4:  call    main
    unimp

    // Trap entry: save the caller-saved registers plus mepc/mstatus.
    .section .text._trap_entry, "ax"
    .balign 4
_trap_entry:
    addi    sp, sp, -80
    sw      ra,  0(sp)
    sw      t0,  4(sp)
    sw      t1,  8(sp)
    sw      t2, 12(sp)
    sw      t3, 16(sp)
    sw      t4, 20(sp)
    sw      t5, 24(sp)
    sw      t6, 28(sp)
    sw      a0, 32(sp)
    sw      a1, 36(sp)
    sw      a2, 40(sp)
    sw      a3, 44(sp)
    sw      a4, 48(sp)
    sw      a5, 52(sp)
    sw      a6, 56(sp)
    sw      a7, 60(sp)
    csrr    t0, mepc
    sw      t0, 64(sp)
    csrr    t0, mstatus
    sw      t0, 68(sp)

    mv      a0, sp
    call    _sarv_trap

    lw      t0, 64(sp)
    csrw    mepc, t0
    lw      t0, 68(sp)
    csrw    mstatus, t0
    lw      ra,  0(sp)
    lw      t0,  4(sp)
    lw      t1,  8(sp)
    lw      t2, 12(sp)
    lw      t3, 16(sp)
    lw      t4, 20(sp)
    lw      t5, 24(sp)
    lw      t6, 28(sp)
    lw      a0, 32(sp)
    lw      a1, 36(sp)
    lw      a2, 40(sp)
    lw      a3, 44(sp)
    lw      a4, 48(sp)
    lw      a5, 52(sp)
    lw      a6, 56(sp)
    lw      a7, 60(sp)
    addi    sp, sp, 80
    mret
"#
);

/// Registers saved on trap entry. Changes are restored on return.
#[repr(C)]
pub struct TrapFrame {
    pub ra: usize,
    pub t: [usize; 7],
    /// a0..a7
    pub a: [usize; 8],
    pub mepc: usize,
    pub mstatus: usize,
}

extern "C" {
    fn SupervisorSoft();
    fn MachineSoft();
    fn SupervisorTimer();
    fn MachineTimer();
    fn SupervisorExternal();
    fn MachineExternal();
    fn ExceptionHandler(frame: &mut TrapFrame);
}

#[no_mangle]
extern "C" fn _sarv_trap(frame: &mut TrapFrame) {
    let cause = crate::csr::mcause();
    // SAFETY: each symbol is either the program's handler, declared with the
    // matching signature by `interrupt!`/`exception!`, or the default below.
    unsafe {
        if cause >> 31 != 0 {
            match cause & 0x7fff_ffff {
                1 => SupervisorSoft(),
                3 => MachineSoft(),
                5 => SupervisorTimer(),
                7 => MachineTimer(),
                9 => SupervisorExternal(),
                11 => MachineExternal(),
                _ => DefaultInterrupt(),
            }
        } else {
            ExceptionHandler(frame)
        }
    }
}

fn report(frame_pc: Option<usize>) -> ! {
    crate::println!(
        "\nTRAP: mcause={:#010x} mepc={:#010x} mtval={:#010x}",
        crate::csr::mcause(),
        frame_pc.unwrap_or_else(crate::csr::mepc),
        crate::csr::mtval()
    );
    crate::exit()
}

#[no_mangle]
extern "C" fn DefaultInterrupt() {
    report(None)
}

#[no_mangle]
extern "C" fn DefaultException(frame: &mut TrapFrame) {
    report(Some(frame.mepc))
}

/// Define an interrupt handler. Names: `SupervisorSoft`, `MachineSoft`,
/// `SupervisorTimer`, `MachineTimer`, `SupervisorExternal`, `MachineExternal`.
///
/// `sarv::interrupt!(MachineTimer, on_tick);` where `fn on_tick()`.
#[macro_export]
macro_rules! interrupt {
    ($name:ident, $path:path) => {
        const _: () = {
            // Rejects misspelled interrupt names at compile time.
            let _ = $crate::interrupt::Interrupt::$name;
            #[export_name = stringify!($name)]
            extern "C" fn handler() {
                let f: fn() = $path;
                f()
            }
        };
    };
}

/// Define the exception handler: `fn(&mut sarv::TrapFrame)`.
/// To skip the faulting instruction, advance `frame.mepc` (by 4 for `ecall`).
#[macro_export]
macro_rules! exception {
    ($path:path) => {
        const _: () = {
            #[export_name = "ExceptionHandler"]
            extern "C" fn handler(frame: &mut $crate::TrapFrame) {
                let f: fn(&mut $crate::TrapFrame) = $path;
                f(frame)
            }
        };
    };
}
