/* t11: WFI with the global enable off.  The privileged spec: WFI must resume when an interrupt that is enabled
 * in mie is pending, independent of mstatus.MIE/SIE (it then simply continues, no trap).  This is the usual
 * "csrci mstatus,MIE; wfi; csrsi mstatus,MIE" idiom, which avoids losing a wake-up between check and sleep.
 * HANG-HINT: WFI never woke up with mstatus.MIE=0; CSR_sleeping_unit is released by irqReady, which includes the global enable (CSRInterInterruptController.v) */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE
    csrw mie, t0                        /* MEIE = 1, mstatus.MIE = 0 */
    IRQ_AFTER 150, PIN_MEI
    wfi
    CHECK_COUNT 0x01, LOG_BASE, 0       /* woke up without a trap */
    csrr t4, mip
    MASK t4, 0x800
    CHECK 0x02, t4, 0x800               /* because MEI is pending */
    csrsi mstatus, 8                    /* now the interrupt is taken */
    WAIT_COUNT 0x03, LOG_BASE, 1, 2000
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
