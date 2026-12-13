/* t13: WFI corner cases around wake-up and pipeline flush.
 * a: Pending interrupt, MIE=1: trap is taken before following instructions.
 * b: Pending interrupt, MIE=0: WFI falls through without a trap.
 * c: Consecutive WFIs with MIE=0 fall through.
 * d: Normal WFI sleep with MIE=0 wakes without taking a trap.
 */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    li   s2, 0
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE | MIE_MSIE
    csrw mie, t0

    PIN_SET PIN_MEI
    DELAY 20
    csrsi mstatus, 8
    wfi
after_a:
    nop
    nop
    WAIT_COUNT 0x01, LOG_BASE, 1, 2000
    li   t4, LOG_BASE
    lw   t4, 48(t4)
    CHECK 0x02, t4, 0
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x03, t4, 0x8000000B

    csrci mstatus, 8
    PIN_SET PIN_MEI
    DELAY 20
    wfi
    CHECK_COUNT 0x10, LOG_BASE, 1

    wfi
    wfi
    CHECK_COUNT 0x11, LOG_BASE, 1

    PIN_SET 0
    DELAY 20

    IRQ_AFTER 100, PIN_MSI
    wfi
    CHECK_COUNT 0x20, LOG_BASE, 1
    csrr t4, mip
    MASK t4, 0x8
    CHECK 0x21, t4, 0x8
    PIN_SET 0
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    li   t0, LOG_BASE
    sw   s2, 48(t0)
    MMIO_W IRQ_NOW, 0, t1, t2
    WAIT_MIP_CLR 0x808
    mret
    TEST_FAIL_CODE
