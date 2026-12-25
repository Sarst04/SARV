/* t06: interrupts across privilege modes and delegation (mideleg = SSI|STI|SEI).
 *   A  S-mode, sstatus.SIE=0: delegated SEI is held off; SIE=1 takes it into S (scause/sepc/sstatus checked)
 *   B  S-mode, SIE=0 and MIE=0: MEI is still taken into M (higher privilege is always enabled), MPP=S
 *   C  S-mode software interrupt through sip.SSIP
 *   D  U-mode, SIE=0 and MIE=0: delegated SEI goes to S (SPP=0), MEI goes to M (MPP=U) */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, m_handler
    csrw mtvec, t0
    la   t0, s_handler
    csrw stvec, t0
    li   t0, 0x222
    csrw mideleg, t0
    li   t0, MIE_MEIE | MIE_SEIE | MIE_SSIE
    csrw mie, t0
    li   t0, 0x1800
    csrc mstatus, t0
    li   t0, 0x0800
    csrs mstatus, t0                    /* MPP = S */
    la   t0, s_phase
    csrw mepc, t0
    mret

s_phase:
    PIN_SET PIN_SEI
    DELAY 300
    CHECK_COUNT 0x01, SLOG_BASE, 0      /* A: sstatus.SIE = 0 holds it off */
    csrr t4, sip
    MASK t4, 0x200
    CHECK 0x02, t4, 0x200               /* SEIP visible in sip */
    csrsi sstatus, 2                    /* SIE = 1 */
sa_begin:
    WAIT_COUNT 0x03, SLOG_BASE, 1, 2000
sa_end:
    LOAD_LOGB t4, SLOG_BASE, 0, F_CAUSE
    CHECK 0x04, t4, 0x80000009          /* scause = SEI */
    LOAD_LOGB t4, SLOG_BASE, 0, F_EPC
    CHECK_RANGE 0x05, t4, sa_begin, sa_end
    LOAD_LOGB t4, SLOG_BASE, 0, F_STATUS
    MASK t4, 0x122
    CHECK 0x06, t4, 0x120               /* on entry: SPP=S, SPIE=1, SIE=0 */
    csrr t4, sstatus
    MASK t4, 0x122
    CHECK 0x07, t4, 0x022               /* after sret: SPP=U, SPIE=1, SIE=1 */

    csrci sstatus, 2                    /* B */
    PIN_SET PIN_MEI
sb_begin:
    WAIT_COUNT 0x10, LOG_BASE, 1, 2000
sb_end:
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x11, t4, 0x8000000B
    LOAD_LOG t4, 0, F_STATUS
    MASK t4, 0x1800
    CHECK 0x12, t4, 0x0800              /* MPP = S */
    LOAD_LOG t4, 0, F_EPC
    CHECK_RANGE 0x13, t4, sb_begin, sb_end

    csrsi sstatus, 2                    /* C */
    csrsi sip, 2                        /* S-mode sets its own SSIP (delegated) */
    WAIT_COUNT 0x20, SLOG_BASE, 2, 2000
    LOAD_LOGB t4, SLOG_BASE, 1, F_CAUSE
    CHECK 0x21, t4, 0x80000001          /* scause = SSI */
    csrr t4, sip
    MASK t4, 2
    CHECK 0x22, t4, 0                   /* handler cleared SSIP */

    csrci sstatus, 2                    /* D: hop to U-mode through the M handler */
    la   a0, u_phase
    li   a7, 1
    ecall

u_phase:
    PIN_SET PIN_SEI
    WAIT_COUNT 0x30, SLOG_BASE, 3, 2000
    LOAD_LOGB t4, SLOG_BASE, 2, F_CAUSE
    CHECK 0x31, t4, 0x80000009          /* taken in U although SIE = 0 */
    LOAD_LOGB t4, SLOG_BASE, 2, F_STATUS
    MASK t4, 0x100
    CHECK 0x32, t4, 0                   /* SPP = U */
    PIN_SET PIN_MEI
    WAIT_COUNT 0x33, LOG_BASE, 2, 2000
    LOAD_LOG t4, 1, F_CAUSE
    CHECK 0x34, t4, 0x8000000B
    LOAD_LOG t4, 1, F_STATUS
    MASK t4, 0x1800
    CHECK 0x35, t4, 0                   /* MPP = U */
    TEST_PASS

    .balign 4
m_handler:
    csrr t0, mcause
    bgez t0, m_sync
    LOG_TRAP
    MMIO_W IRQ_NOW, 0, t1, t2
    WAIT_MIP_CLR 0x800
    mret
m_sync:
    li   t1, 9
    bne  t0, t1, m_bad                  /* only ecall-from-S is expected */
    li   t1, 0x1800
    csrc mstatus, t1                    /* MPP = U */
    csrw mepc, a0
    mret
m_bad:
    li   t5, 0xEE
    li   t6, 0
    csrr t4, mcause
    j    test_fail

    .balign 4
s_handler:
    csrr t0, scause
    bgez t0, s_bad
    SLOG_TRAP
    csrr t3, scause
    andi t3, t3, 0x3f
    li   t1, 1
    bne  t3, t1, s_ack_sei
    csrci sip, 2                        /* SSI: clear SSIP */
    WAIT_SIP_CLR 0x002
    sret
s_ack_sei:
    MMIO_W IRQ_NOW, 0, t1, t2           /* SEI: drop the pin */
    WAIT_SIP_CLR 0x200
    sret
s_bad:
    li   t5, 0xEF
    li   t6, 0
    csrr t4, scause
    j    test_fail
    TEST_FAIL_CODE
