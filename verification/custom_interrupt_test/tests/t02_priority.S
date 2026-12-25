/* t02: five interrupts pending at once (MEI, MSI, MTI, SEI, SSI), all enabled.
 * They must be taken one after the other in the architected order 11, 3, 7, 9, 1. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    MMIO_W MTIMECMPH, 0                 /* mtimecmp = 0: MTI pending from now on */
    MMIO_W MTIMECMP, 0
    li   t0, MIE_MEIE | MIE_MSIE | MIE_MTIE | MIE_SEIE | MIE_SSIE
    csrw mie, t0
    PIN_SET (PIN_MEI|PIN_MSI|PIN_SEI)
    csrsi mip, 2                        /* SSIP */
    li   t5, LOG_BASE
    li   t6, PIN_MEI | PIN_MSI | PIN_SEI
    sw   t6, 8(t5)                      /* pin shadow for the handler */
    DELAY 60
    csrr t4, mip
    MASK t4, 0xA8A
    CHECK 0x01, t4, 0xA8A               /* all five pending bits visible, MIE still 0 */
    CHECK_COUNT 0x02, LOG_BASE, 0       /* and none taken while MIE = 0 */
    csrsi mstatus, 8
    WAIT_COUNT 0x03, LOG_BASE, 5, 4000
    LOAD_LOG t4, 0, F_CAUSE
    CHECK 0x10, t4, 0x8000000B          /* 1st: MEI */
    LOAD_LOG t4, 1, F_CAUSE
    CHECK 0x11, t4, 0x80000003          /* 2nd: MSI */
    LOAD_LOG t4, 2, F_CAUSE
    CHECK 0x12, t4, 0x80000007          /* 3rd: MTI */
    LOAD_LOG t4, 3, F_CAUSE
    CHECK 0x13, t4, 0x80000009          /* 4th: SEI */
    LOAD_LOG t4, 4, F_CAUSE
    CHECK 0x14, t4, 0x80000001          /* 5th: SSI */
    DELAY 200
    CHECK_COUNT 0x15, LOG_BASE, 5       /* nothing left over */
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    csrr t3, mcause
    li   t1, 0x8000000B
    beq  t3, t1, ack_mei
    li   t1, 0x80000003
    beq  t3, t1, ack_msi
    li   t1, 0x80000007
    beq  t3, t1, ack_mti
    li   t1, 0x80000009
    beq  t3, t1, ack_sei
    li   t1, 0x80000001
    beq  t3, t1, ack_ssi
    li   t5, 0xEE                       /* unexpected cause */
    li   t6, 0
    csrr t4, mcause
    j    test_fail
ack_mei:
    PIN_CLR_H PIN_MEI
    WAIT_MIP_CLR 0x800
    mret
ack_msi:
    PIN_CLR_H PIN_MSI
    WAIT_MIP_CLR 0x008
    mret
ack_sei:
    PIN_CLR_H PIN_SEI
    WAIT_MIP_CLR 0x200
    mret
ack_mti:
    MMIO_W MTIMECMPH, 0xFFFFFFFF, t1, t2
    MMIO_W MTIMECMP,  0xFFFFFFFF, t1, t2
    WAIT_MIP_CLR 0x080
    mret
ack_ssi:
    csrci mip, 2
    WAIT_MIP_CLR 0x002
    mret
    TEST_FAIL_CODE
