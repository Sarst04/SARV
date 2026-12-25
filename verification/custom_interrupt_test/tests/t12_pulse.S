/* t12: MEI pulses of 1..32 clocks; the handler drops the pin and returns at once (no waiting for mip).
 * A pulse may be ignored or taken (possibly twice), but every trap that is taken must report mcause =
 * interrupt/MEI - never cause 0 or a non-interrupt cause, which software would read as an exception.
 * Pulses of >= 24 clocks must always be taken. */
#include "../irq.h"
    TEST_START
    ZERO_MEM LOG_BASE, 0x800
    la   t0, trap_handler
    csrw mtvec, t0
    li   t0, MIE_MEIE
    csrw mie, t0
    csrsi mstatus, 8
    li   s2, 1                          /* pulse width */
pulse:
    li   t5, LOG_BASE
    lw   s4, 0(t5)                      /* entries before */
    MMIO_W IRQ_VAL, PIN_MEI
    li   t5, IRQ_WIDTH
    sw   s2, 0(t5)
    MMIO_W IRQ_DELAY, 20
    DELAY 300
    li   t5, LOG_BASE
    lw   s5, 0(t5)                      /* entries after */
    sub  s6, s5, s4                     /* traps caused by this pulse */
    li   t6, 3
    CHECK_LTU 0x10, s6, t6              /* at most two */
    li   t6, 24
    bltu s2, t6, pulse_short
    li   t6, 1
    CHECK_GEU 0x11, s6, t6              /* a long pulse must be taken */
pulse_short:
    mv   s7, s4                         /* every new entry must report MEI (pulse width = s2) */
pulse_ent:
    bgeu s7, s5, pulse_next
    slli t6, s7, 5
    li   t5, LOG_BASE
    add  t6, t6, t5
    lw   a0, 16(t6)
    CHECK 0x12, a0, 0x8000000B
    addi s7, s7, 1
    j    pulse_ent
pulse_next:
    addi s2, s2, 1
    li   t6, 33
    bltu s2, t6, pulse
    TEST_PASS

    .balign 4
trap_handler:
    LOG_TRAP
    MMIO_W IRQ_NOW, 0, t1, t2
    mret
    TEST_FAIL_CODE
