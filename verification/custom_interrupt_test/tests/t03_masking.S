/* t03: enable gating.  A pending MEI must be held off by mie.MEIE=0 and by mstatus.MIE=0, taken as soon as
 * both are set (not before the instruction that sets them), and masked again when the handler clears MEIE. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    csrsi mstatus, 8                    /* MIE = 1, mie = 0 */
    PIN_SET PIN_MEI
    DELAY 100
    csrr t4, mip
    MASK t4, 0x800
    CHECK 0x01, t4, 0x800               /* MEIP visible although masked */
    CHECK_COUNT 0x02, LOG_BASE, 0       /* mie.MEIE = 0: not taken */
    csrci mstatus, 8                    /* MIE = 0 */
    li   t0, MIE_MEIE
    csrs mie, t0                        /* MEIE = 1 */
    DELAY 100
    CHECK_COUNT 0x03, LOG_BASE, 0       /* mstatus.MIE = 0: not taken */
    csrsi mstatus, 8
after_enable:
    WAIT_COUNT 0x04, LOG_BASE, 1, 2000
tail:
    LOAD_LOG t4, 0, F_EPC
    CHECK_RANGE 0x05, t4, after_enable, tail     /* taken at/after the MIE write, never before it */
    DELAY 300
    CHECK_COUNT 0x06, LOG_BASE, 1       /* level still high but handler cleared MEIE: not re-taken */
    PIN_SET 0
    li   t0, MIE_MEIE
    csrs mie, t0
    DELAY 100
    CHECK_COUNT 0x07, LOG_BASE, 1       /* source gone: nothing happens */
    PIN_SET PIN_MEI
    WAIT_COUNT 0x08, LOG_BASE, 2, 2000  /* level interrupt is taken again */
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    li   t1, MIE_MEIE
    csrc mie, t1                        /* mask the source, leave the pin asserted */
    mret
    TEST_FAIL_CODE
