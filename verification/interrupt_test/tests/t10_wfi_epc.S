/* t10: WFI interrupt wake-up.
 * Verify that an interrupt is taken and execution resumes after WFI.
 */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    li   s2, 0
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE
    csrw mie, t0
    csrsi mstatus, 8

    IRQ_AFTER 150, PIN_MEI
    wfi

after_wfi:
    addi s2, s2, 1
    addi s2, s2, 1
    addi s2, s2, 1

    WAIT_COUNT 0x01, LOG_BASE, 1, 2000
    CHECK 0x02, s2, 3
    CHECK_COUNT 0x03, LOG_BASE, 1

    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x04, t4, 0x8000000B

    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    MMIO_W IRQ_NOW, 0, t1, t2
    WAIT_MIP_CLR 0x800
    mret
    TEST_FAIL_CODE
