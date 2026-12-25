/* t08: interrupt precision.  A 128-iteration kernel (mul, load/store, load-use, CSR read-write, data-dependent
 * branch, call/return, mixed 16/32-bit code) is run once with interrupts off to get a golden checksum, then
 * 128 more times with one MEI injected at a different clock each run.  Lost, replayed or half-executed
 * instructions change the checksum; mepc must stay inside the kernel. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x400
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE
    csrw mie, t0
    jal  s5, init_scratch
    jal  s1, work
    mv   s0, a0                         /* golden checksum */
    jal  s5, init_scratch
    jal  s1, work
    CHECK_R 0x01, a0, s0                /* the kernel itself is deterministic */
    li   s2, 0
sweep:
    jal  s5, init_scratch
    li   t5, LOG_BASE
    sw   zero, 0(t5)                    /* interrupt count */
    sw   zero, 4(t5)                    /* last mepc */
    li   t6, 13
    mul  s3, s2, t6
    addi s3, s3, 40                     /* injection delay */
    MMIO_W IRQ_VAL, PIN_MEI
    MMIO_W IRQ_WIDTH, 0
    li   t5, IRQ_DELAY
    sw   s3, 0(t5)
    csrsi mstatus, 8
    jal  s1, work
    csrci mstatus, 8
    CHECK_R 0x02, a0, s0                /* same result as without the interrupt (s2 = run index) */
    li   t4, LOG_BASE
    lw   t4, 0(t4)
    CHECK 0x03, t4, 1                   /* exactly one interrupt */
    li   t4, LOG_BASE + 4
    lw   t4, 0(t4)
    CHECK_RANGE 0x04, t4, work, work_end
    addi s2, s2, 1
    li   t6, 128
    bltu s2, t6, sweep
    TEST_PASS

init_scratch:
    li   t5, WORK_BASE
    li   t6, WORK_BASE + 128
1:  sw   zero, 0(t5)
    addi t5, t5, 4
    bltu t5, t6, 1b
    jr   s5

work:
    csrw mscratch, zero
    li   a0, 0x1234567
    li   a1, WORK_BASE
    li   a2, 128
    li   a3, 1
w_loop:
    mul  a4, a0, a3
    addi a3, a3, 3
    add  a0, a0, a4
    srli a5, a0, 7
    xor  a0, a0, a5
    andi t4, a2, 31
    slli t4, t4, 2
    add  t4, t4, a1
    lw   t5, 0(t4)
    add  a0, a0, t5
    sw   a0, 0(t4)
    lw   t6, 0(t4)
    add  a0, a0, t6
    csrrw t5, mscratch, a0
    add  a0, a0, t5
    andi t5, a0, 1
    beqz t5, w_skip
    addi a0, a0, 11
w_skip:
    jal  ra, leaf
    addi a2, a2, -1
    bnez a2, w_loop
    jr   s1
leaf:
    slli a4, a0, 1
    add  a0, a0, a4
    ret
work_end:

    .balign 4
trap_handler:
    li   t0, LOG_BASE
    lw   t1, 0(t0)
    addi t1, t1, 1
    sw   t1, 0(t0)
    csrr t1, mepc
    sw   t1, 4(t0)
    li   t2, IRQ_NOW
    sw   zero, 0(t2)
    WAIT_MIP_CLR 0x800
    mret
    TEST_FAIL_CODE
