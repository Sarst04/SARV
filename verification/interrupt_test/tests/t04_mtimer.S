/* t04: machine timer interrupt from the CLINT.  Must not fire before mtime >= mtimecmp, must fire soon after. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MTIE
    csrw mie, t0
    li   t5, MTIME
    lw   a0, 0(t5)
    addi s0, a0, 400                    /* compare value */
    li   t5, MTIMECMPH
    sw   zero, 0(t5)
    li   t5, MTIMECMP
    sw   s0, 0(t5)
    csrsi mstatus, 8
    WAIT_COUNT 0x01, LOG_BASE, 1, 4000
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x02, t4, 0x80000007          /* mcause = MTI */
    LOAD_LOG t4, 0, F_IP
    MASK t4, 0x80
    CHECK 0x03, t4, 0x80                /* MTIP set in the handler */
    LOAD_LOG t4, 0, F_X                 /* mtime sampled on handler entry */
    CHECK_GEU 0x04, t4, s0              /* not taken early */
    addi s1, s0, 1000
    CHECK_LTU 0x05, t4, s1              /* and not absurdly late */
    DELAY 300
    CHECK_COUNT 0x06, LOG_BASE, 1       /* handler moved mtimecmp away: no second interrupt */
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    li   t3, MTIME
    lw   t3, 0(t3)
    sw   t3, 32(t2)                     /* field F_X */
    MMIO_W MTIMECMPH, 0xFFFFFFFF, t1, t2
    MMIO_W MTIMECMP,  0xFFFFFFFF, t1, t2
    WAIT_MIP_CLR 0x080
    mret
    TEST_FAIL_CODE
