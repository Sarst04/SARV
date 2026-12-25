// rvmodel_macros.h
// RVMODEL macro definitions for SARV in its Verilator testbench (verification/tb/tb_verif.v).
// SPDX-License-Identifier: Apache-2.0

#ifndef _RVMODEL_MACROS_H
#define _RVMODEL_MACROS_H

// The data RAM is preloaded by the testbench from the ELF (verification/act4/run_sarv.py), so
// there is no DUT specific data and no boot copy loop.
#define RVMODEL_DATA_SECTION

// SARV implements the standard M-mode CSRs (mstatus, mtvec, mepc, mcause, mtval, mscratch, ...).
#define STANDARD_SM_SUPPORTED

// Testbench / SoC addresses (hw/models/SOC.v and verification/tb/tb_verif.v)
.EQU SARV_UART_TX,      0x10000000   // word store: the low byte is printed
.EQU SARV_SIM_END,      0x20000000   // any store ends the simulation
.EQU SARV_IRQ_BASE,     0x30000000   // interrupt pin injector
.EQU SARV_IRQ_SET,      0x10         //   pins |= data   (bit0 MEI, bit1 MSI, bit2 SEI)
.EQU SARV_IRQ_CLR,      0x14         //   pins &= ~data
.EQU SARV_CLINT_BASE,   0xfff40000

##### STARTUP #####

// No boot operations are needed: the testbench loads the ROM and the RAM images before reset ends.
//#define RVMODEL_BOOT

// SARV has no access fault exception (an access outside of the memory map reads as undriven or
// is ignored), so RVMODEL_ACCESS_FAULT_ADDRESS is not defined and those tests are not generated.

##### TERMINATION #####

// The testbench ends the simulation on a store to SARV_SIM_END. Pass or fail is reported by the
// RVCP-SUMMARY line the framework prints on the UART before halting; the stored value is 0 for
// pass and 1 for fail so that it is visible in a waveform as well.
#define RVMODEL_HALT_PASS  \
  li t0, SARV_SIM_END      ;\
  sw x0, 0(t0)             ;\
  self_loop_pass:          ;\
    j self_loop_pass       ;

#define RVMODEL_HALT_FAIL  \
  li t0, SARV_SIM_END      ;\
  li t1, 1                 ;\
  sw t1, 0(t0)             ;\
  self_loop_fail:          ;\
    j self_loop_fail       ;

##### IO #####

// The UART has no status register to wait on for transmit.
#define RVMODEL_IO_WRITE_STR(_R1, _R2, _R3, _STR_PTR) \
1:                           ;                        \
  lbu  _R1, 0(_STR_PTR)      ; /* Load byte */        \
  beqz _R1, 3f               ; /* Exit if null */     \
2:                           ;                        \
  li   _R2, SARV_UART_TX     ;                        \
  sw   _R1, 0(_R2)           ;                        \
  addi _STR_PTR, _STR_PTR, 1 ; /* Next char */        \
  j 1b                       ; /* Loop */             \
3:

##### Interrupt Latency #####

// Loop iterations the framework waits for a pending interrupt to be taken. SARV drains its
// pipeline before taking an interrupt (docs/csr_interrupts.md), which takes a few dozen clocks
// with the testbench's random memory latency.
#define RVMODEL_INTERRUPT_LATENCY 20

##### Machine Timer #####

// mtime ticks once per clock. The framework arms mtimecmp = mtime + this delay and has to finish
// its setup (including trap round trips) before the interrupt fires; with SARV's multi-clock
// instructions and the random memory latency that takes several thousand clocks.
#define RVMODEL_TIMER_INT_SOON_DELAY 20000

#define RVMODEL_MTIME_ADDRESS     (0xfff40000 + 0xbff8)
#define RVMODEL_MTIMECMP_ADDRESS  (0xfff40000 + 0x4000)

##### Machine Interrupts #####

// MEI, MSI and SEI are external pins of the core, driven by the testbench injector. SARV's CLINT
// model has no msip register, so MSI also goes through the injector.
#define RVMODEL_SET_MEXT_INT(_R1, _R2)                    \
    li _R1, SARV_IRQ_BASE                ;                \
    li _R2, 1                            ;                \
    sw _R2, SARV_IRQ_SET(_R1)

#define RVMODEL_CLR_MEXT_INT(_R1, _R2)                    \
    li _R1, SARV_IRQ_BASE                ;                \
    li _R2, 1                            ;                \
    sw _R2, SARV_IRQ_CLR(_R1)

#define RVMODEL_SET_MSW_INT(_R1, _R2)                     \
    li _R1, SARV_IRQ_BASE                ;                \
    li _R2, 2                            ;                \
    sw _R2, SARV_IRQ_SET(_R1)

#define RVMODEL_CLR_MSW_INT(_R1, _R2)                     \
    li _R1, SARV_IRQ_BASE                ;                \
    li _R2, 2                            ;                \
    sw _R2, SARV_IRQ_CLR(_R1)

// SEI is a core pin as well (SARV_IRQ bit 2). It is seen in mip.SEIP, and S-mode tests use it instead of
// writing mip.SEIP from software.
#define RVMODEL_SET_SEXT_INT(_R1, _R2)                    \
    li _R1, SARV_IRQ_BASE                ;                \
    li _R2, 4                            ;                \
    sw _R2, SARV_IRQ_SET(_R1)

#define RVMODEL_CLR_SEXT_INT(_R1, _R2)                    \
    li _R1, SARV_IRQ_BASE                ;                \
    li _R2, 4                            ;                \
    sw _R2, SARV_IRQ_CLR(_R1)

#endif // _RVMODEL_MACROS_H
