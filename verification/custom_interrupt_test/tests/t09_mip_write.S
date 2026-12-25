/* t09: writing the read-only pending bits of mip (MEIP/MTIP/MSIP) must not raise an interrupt.
 */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE | MIE_MTIE | MIE_MSIE
    csrw mie, t0
    csrsi mstatus, 8
    li   t0, 0x888
    csrw mip, t0
    DELAY 200
    CHECK_COUNT 0x01, LOG_BASE, 0       /* no interrupt from a write to read-only bits */
    csrr t4, mip
    MASK t4, 0x888
    CHECK 0x02, t4, 0                   /* and they did not stick */

    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    MMIO_W IRQ_NOW, 0, t1, t2
    mret
    TEST_FAIL_CODE
