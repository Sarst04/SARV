/*
 * irq.h : shared definitions and macros for the SARV interrupt tests.
 *
 * Every test is a self-checking bare-metal program (assembled with the C preprocessor).  It
 * ends by writing a verdict into the signature window and then the sim-end address:
 *     sig[0] = PASS_MAGIC                      -> pass
 *     sig[0] = FAIL_MAGIC, sig[1] = check id,  -> fail   (sig[2] = expected, sig[3] = got)
 * run_interrupt.py prints the source line of the failing check.
 *
 * Register convention (so that a handler never needs to save anything):
 *   t0-t3     trap handlers only
 *   t4-t6     scratch of the CHECK_* / MMIO_W / DELAY macros (main code)
 *   everything else belongs to the main code
 */
#ifndef IRQ_H
#define IRQ_H

#define SIG_BASE    0x80001000
#define LOG_BASE    0x80002000          /* M-mode trap log                                    */
#define SLOG_BASE   0x80002400          /* S-mode trap log                                    */
#define WORK_BASE   0x80003000          /* scratch data of the precision test                 */

#define END_ADDR    0x20000000          /* a store here ends the simulation                   */
#define IRQ_NOW     0x30000000          /* testbench interrupt injector, see tb_verif.v       */
#define IRQ_VAL     0x30000004
#define IRQ_WIDTH   0x30000008
#define IRQ_DELAY   0x3000000C

#define MTIMECMP    0xfff44000          /* CLINT (hw/models/Clint/clint.v)                    */
#define MTIMECMPH   0xfff44004
#define MTIME       0xfff4bff8

#define PASS_MAGIC  0x600D600D
#define FAIL_MAGIC  0xBAD0BAD0

#define PIN_MEI     1
#define PIN_MSI     2
#define PIN_SEI     4

#define MIE_SSIE    0x002
#define MIE_MSIE    0x008
#define MIE_SEIE    0x200
#define MIE_MTIE    0x080
#define MIE_MEIE    0x800

/* trap log: word 0 = entry count, word 2 = pin shadow, then 32-byte entries from +16 */
#define F_CAUSE     0
#define F_EPC       1
#define F_STATUS    2
#define F_IP        3
#define F_X         4                   /* free for the handler (e.g. mtime, vector number)    */

    .macro TEST_START
    .option rvc
    .section .init.reset, "ax"
    .globl _start
_start:
    .endm

    /* store a constant to an address (default scratch t5/t6; handlers pass t1/t2) */
    .macro MMIO_W addr, val, r1=t5, r2=t6
    li   \r1, \addr
    li   \r2, \val
    sw   \r2, 0(\r1)
    .endm

    .macro PIN_SET val
    MMIO_W IRQ_NOW, \val
    .endm

    /* raise <val> on the pins <delay> clocks from now, for <width> clocks (0 = until cleared) */
    .macro IRQ_AFTER delay, val, width=0
    MMIO_W IRQ_VAL,   \val
    MMIO_W IRQ_WIDTH, \width
    MMIO_W IRQ_DELAY, \delay
    .endm

    .macro DELAY n
    li   t5, \n
1:  addi t5, t5, -1
    bnez t5, 1b
    .endm

    .macro ZERO_MEM base, bytes
    li   t5, \base
    li   t6, \base + \bytes
1:  sw   zero, 0(t5)
    addi t5, t5, 4
    bltu t5, t6, 1b
    .endm

    .macro MASK reg, mask
    li   t5, \mask
    and  \reg, \reg, t5
    .endm

    /* ---- verdicts ---- */
    .macro TEST_PASS
    li   t3, SIG_BASE
    li   t2, PASS_MAGIC
    sw   t2, 0(t3)
    li   t3, END_ADDR
    sw   zero, 0(t3)
1:  j    1b
    .endm

    /* expects t5 = check id, t6 = expected, t4 = got */
    .macro TEST_FAIL_CODE
test_fail:
    li   t3, SIG_BASE
    li   t2, FAIL_MAGIC
    sw   t2, 0(t3)
    sw   t5, 4(t3)
    sw   t6, 8(t3)
    sw   t4, 12(t3)
    li   t3, END_ADDR
    sw   zero, 0(t3)
1:  j    1b
    .endm

    /* ---- checks (main code only; never pass t4/t5/t6 as <got> except t4) ---- */
    .macro CHECK id, got, exp               /* got == immediate */
    li   t6, \exp
    beq  \got, t6, 1f
    li   t5, \id
    mv   t4, \got
    j    test_fail
1:
    .endm

    .macro CHECK_R id, got, ref             /* got == register */
    beq  \got, \ref, 1f
    li   t5, \id
    mv   t6, \ref
    mv   t4, \got
    j    test_fail
1:
    .endm

    .macro CHECK_GEU id, got, ref           /* got >= ref, unsigned */
    bgeu \got, \ref, 1f
    li   t5, \id
    mv   t6, \ref
    mv   t4, \got
    j    test_fail
1:
    .endm

    .macro CHECK_LTU id, got, ref           /* got < ref, unsigned */
    bltu \got, \ref, 1f
    li   t5, \id
    mv   t6, \ref
    mv   t4, \got
    j    test_fail
1:
    .endm

    .macro CHECK_RANGE id, got, lo, hi      /* lo <= got < hi */
    la   t6, \lo
    bltu \got, t6, 2f
    la   t6, \hi
    bltu \got, t6, 1f
2:  li   t5, \id
    mv   t4, \got
    j    test_fail
1:
    .endm

    .macro CHECK_COUNT id, base, exp        /* trap-log entry count == exp */
    li   t4, \base
    lw   t4, 0(t4)
    CHECK \id, t4, \exp
    .endm

    /* wait (bounded) until the log at <base> holds at least n entries */
    .macro WAIT_COUNT id, base, n, iters
    li   t5, \iters
1:  li   t4, \base
    lw   t4, 0(t4)
    li   t6, \n
    bgeu t4, t6, 2f
    addi t5, t5, -1
    bnez t5, 1b
    li   t5, \id
    j    test_fail
2:
    .endm

    .macro LOAD_LOGB rd, base, idx, field
    li   \rd, \base + 16 + (\idx) * 32 + (\field) * 4
    lw   \rd, 0(\rd)
    .endm

    .macro LOAD_LOG rd, idx, field
    LOAD_LOGB \rd, LOG_BASE, \idx, \field
    .endm

    /* ---- handler helpers (clobber t0-t3 only) ---- */
    .macro LOG_TRAP_X base, cause, epc, status, ip
    li   t0, \base
    lw   t1, 0(t0)
    slli t2, t1, 5
    add  t2, t2, t0                     /* t2 = entry base, field k at 16+4k(t2) */
    csrr t3, \cause
    sw   t3, 16(t2)
    csrr t3, \epc
    sw   t3, 20(t2)
    csrr t3, \status
    sw   t3, 24(t2)
    csrr t3, \ip
    sw   t3, 28(t2)
    addi t1, t1, 1
    sw   t1, 0(t0)
    .endm

    .macro LOG_TRAP
    LOG_TRAP_X LOG_BASE, mcause, mepc, mstatus, mip
    .endm

    .macro SLOG_TRAP
    LOG_TRAP_X SLOG_BASE, scause, sepc, sstatus, sip
    .endm

    /* The pin -> mip path has latency: after dropping a source, a handler waits until mip/sip show it gone,
       otherwise mret could re-enable interrupts while the stale pending bit is still visible.            */
    .macro WAIT_MIP_CLR mask
1:  csrr t3, mip
    li   t2, \mask
    and  t3, t3, t2
    bnez t3, 1b
    .endm

    .macro WAIT_SIP_CLR mask
1:  csrr t3, sip
    li   t2, \mask
    and  t3, t3, t2
    bnez t3, 1b
    .endm

    /* clear one pin using the shadow kept at LOG_BASE+8 */
    .macro PIN_CLR_H bit
    li   t0, LOG_BASE
    lw   t1, 8(t0)
    li   t2, \bit
    not  t2, t2
    and  t1, t1, t2
    sw   t1, 8(t0)
    li   t2, IRQ_NOW
    sw   t1, 0(t2)
    .endm

#endif
