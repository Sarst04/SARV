/* t07: WFI.
 *   a  MIE=1: sleeps until MEI, which is then taken right after the WFI
 *   b  an interrupt that is not enabled in mie does not wake the hart; an enabled one (MSI) does
 * (exact mepc = WFI+4 is t10, waking with mstatus.MIE=0 is t11) */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE
    csrw mie, t0
    csrsi mstatus, 8
    IRQ_AFTER 150, PIN_MEI
    wfi
after_wfi:
    nop
    nop
    nop
    WAIT_COUNT 0x01, LOG_BASE, 1, 2000
wfi_end:
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x02, t4, 0x8000000B
    LOAD_LOG t4, 0, F_EPC
    CHECK_RANGE 0x03, t4, after_wfi, wfi_end     /* taken right after the WFI */

    li   t0, MIE_MSIE                   /* b: MEIE = 0, MSIE = 1 */
    csrw mie, t0
    PIN_SET PIN_MEI                     /* disabled source, already pending */
    li   t5, MTIME
    lw   s2, 0(t5)
    IRQ_AFTER 300, PIN_MSI
    wfi
    nop
    WAIT_COUNT 0x10, LOG_BASE, 2, 2000
    li   t5, MTIME
    lw   s3, 0(t5)
    sub  s3, s3, s2
    li   s4, 250
    CHECK_GEU 0x11, s3, s4              /* slept until the enabled MSI: the disabled MEI did not wake the hart */
    LOAD_LOG t4, 1, F_CAUSE
    CHECK 0x12, t4, 0x80000003          /* the wake-up interrupt was MSI */
    PIN_SET 0
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    MMIO_W IRQ_NOW, 0, t1, t2
    WAIT_MIP_CLR 0x808
    mret
    TEST_FAIL_CODE
