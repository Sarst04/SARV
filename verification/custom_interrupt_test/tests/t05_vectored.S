/* t05: mtvec vectored mode.  Interrupts go to BASE + 4*cause, synchronous exceptions (ecall) to BASE. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, vec_table
    ori  t0, t0, 1                      /* MODE = vectored */
    csrw mtvec, t0
    li   t0, MIE_MEIE | MIE_MSIE | MIE_MTIE | MIE_SEIE
    csrw mie, t0
    csrsi mstatus, 8
    ecall                               /* exception: BASE (slot 0) */
    CHECK_COUNT 0x01, LOG_BASE, 1
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x02, t4, 11                  /* ecall from M-mode */
    LOAD_LOG t4, 0, F_X
    CHECK 0x03, t4, 0                   /* entered through the BASE slot */

    PIN_SET PIN_MEI
    WAIT_COUNT 0x10, LOG_BASE, 2, 2000
    LOAD_LOG t4, 1, F_CAUSE
    CHECK 0x11, t4, 0x8000000B
    LOAD_LOG t4, 1, F_X
    CHECK 0x12, t4, 11                  /* MEI entered BASE + 44 */

    PIN_SET PIN_MSI
    WAIT_COUNT 0x20, LOG_BASE, 3, 2000
    LOAD_LOG t4, 2, F_CAUSE
    CHECK 0x21, t4, 0x80000003
    LOAD_LOG t4, 2, F_X
    CHECK 0x22, t4, 3                   /* MSI entered BASE + 12 */

    MMIO_W MTIMECMPH, 0
    MMIO_W MTIMECMP, 0
    WAIT_COUNT 0x30, LOG_BASE, 4, 2000
    LOAD_LOG t4, 3, F_CAUSE
    CHECK 0x31, t4, 0x80000007
    LOAD_LOG t4, 3, F_X
    CHECK 0x32, t4, 7                   /* MTI entered BASE + 28 */

    PIN_SET PIN_SEI
    WAIT_COUNT 0x40, LOG_BASE, 5, 2000
    LOAD_LOG t4, 4, F_CAUSE
    CHECK 0x41, t4, 0x80000009
    LOAD_LOG t4, 4, F_X
    CHECK 0x42, t4, 9                   /* SEI entered BASE + 36 */
    TEST_PASS

    .balign 64
    .option push
    .option norvc
vec_table:
    j    h_base                         /* 0  exceptions */
    j    h_bad
    j    h_bad
    j    h_msi                          /* 3  */
    j    h_bad
    j    h_bad
    j    h_bad
    j    h_mti                          /* 7  */
    j    h_bad
    j    h_sei                          /* 9  */
    j    h_bad
    j    h_mei                          /* 11 */
    j    h_bad
    j    h_bad
    j    h_bad
    j    h_bad
    .option pop

h_base:
    LOG_TRAP
    sw   zero, 32(t2)
    csrr t1, mepc
    addi t1, t1, 4
    csrw mepc, t1
    mret
h_mei:
    LOG_TRAP
    li   t1, 11
    sw   t1, 32(t2)
    MMIO_W IRQ_NOW, 0, t1, t3
    WAIT_MIP_CLR 0x800
    mret
h_msi:
    LOG_TRAP
    li   t1, 3
    sw   t1, 32(t2)
    MMIO_W IRQ_NOW, 0, t1, t3
    WAIT_MIP_CLR 0x008
    mret
h_mti:
    LOG_TRAP
    li   t1, 7
    sw   t1, 32(t2)
    MMIO_W MTIMECMPH, 0xFFFFFFFF, t1, t3
    MMIO_W MTIMECMP,  0xFFFFFFFF, t1, t3
    WAIT_MIP_CLR 0x080
    mret
h_sei:
    LOG_TRAP
    li   t1, 9
    sw   t1, 32(t2)
    MMIO_W IRQ_NOW, 0, t1, t3
    WAIT_MIP_CLR 0x200
    mret
h_bad:
    li   t5, 0xEE                       /* wrong vector */
    li   t6, 0
    csrr t4, mcause
    j    test_fail
    TEST_FAIL_CODE
