// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : Reset and startup code.
// Project       : MicroPython on SARV
// =============================================================================
// Reset entry and trap vector.
    .section .init.reset, "ax"
    .globl _start
_start:
    .option push
    .option norelax
    la      gp, __global_pointer$
    .option pop
    la      sp, _stack_top
    la      t0, trap_entry
    csrw    mtvec, t0

    // copy .data from ROM to RAM
    la      a0, _data_load
    la      a1, _data_start
    la      a2, _data_end
1:  bgeu    a1, a2, 2f
    lw      t0, 0(a0)
    sw      t0, 0(a1)
    addi    a0, a0, 4
    addi    a1, a1, 4
    j       1b

    // clear .bss
2:  la      a1, _bss_start
    la      a2, _bss_end
3:  bgeu    a1, a2, 4f
    sw      zero, 0(a1)
    addi    a1, a1, 4
    j       3b

4:  call    main
    call    sarv_trap_report    // not reached: main never returns

    .balign 4
trap_entry:
    la      sp, _stack_top
    csrr    a0, mcause
    csrr    a1, mepc
    csrr    a2, mtval
    call    sarv_trap_report
