/* t01: one machine external interrupt, direct mtvec.
 * Checks mcause, mepc, mstatus (MPP/MPIE/MIE) on entry and after mret, mip visibility, single delivery. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE
    csrw mie, t0
    csrsi mstatus, 8                    /* MIE = 1 */
wait_begin:
    IRQ_AFTER 40, PIN_MEI
    WAIT_COUNT 0x01, LOG_BASE, 1, 2000  /* the interrupt never arrived */
wait_end:
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x02, t4, 0x8000000B          /* mcause = interrupt, MEI */
    LOAD_LOG t4, 0, F_EPC
    CHECK_RANGE 0x03, t4, wait_begin, wait_end   /* mepc points into the interrupted loop */
    LOAD_LOG t4, 0, F_STATUS
    MASK t4, 0x1888
    CHECK 0x04, t4, 0x1880              /* on entry: MPP=M, MPIE=1, MIE=0 */
    LOAD_LOG t4, 0, F_IP
    MASK t4, 0x800
    CHECK 0x05, t4, 0x800               /* MEIP visible in mip inside the handler */
    DELAY 300
    CHECK_COUNT 0x06, LOG_BASE, 1       /* delivered exactly once */
    csrr t4, mstatus
    MASK t4, 0x1888
    CHECK 0x07, t4, 0x0088              /* after mret: MIE=MPIE=1, MPIE=1, MPP=U */
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    MMIO_W IRQ_NOW, 0, t1, t2           /* drop the source */
    WAIT_MIP_CLR 0x800
    mret
    TEST_FAIL_CODE
