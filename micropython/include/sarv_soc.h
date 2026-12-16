// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : SARV SoC definitions.
// Project       : MicroPython on SARV
// =============================================================================
// SARV SoC memory map and register access (single source of truth for the firmware).
// Keep in sync with hw/models/SOC.v and hw/models/Uart/uart.v.
#ifndef SARV_SOC_H
#define SARV_SOC_H

#include <stdint.h>

#define SARV_REG32(addr)    (*(volatile uint32_t *)(addr))

// Memory map
#define SARV_ROM_BASE       0x00000000u     // instruction memory (code + .rodata + .data image)
#define SARV_RAM_BASE       0x80000000u     // data memory
#define SARV_UART_BASE      0x10000000u
#define SARV_SIMEND_ADDR    0x20000000u     // any write ends the simulation
#define SARV_CLINT_BASE     0xfff40000u

// UART (simulation model, stdin/stdout)
#define SARV_UART_DATA      SARV_REG32(SARV_UART_BASE + 0x0)    // write: transmit, read: receive
#define SARV_UART_STATUS    SARV_REG32(SARV_UART_BASE + 0x4)    // bit0: received character ready
#define SARV_UART_RX_READY  (1u << 0)

// CLINT: mtime counts once per clock cycle
#define SARV_MTIME_LO       SARV_REG32(SARV_CLINT_BASE + 0xBFF8)
#define SARV_MTIME_HI       SARV_REG32(SARV_CLINT_BASE + 0xBFFC)

// Clock frequency in Hz.
#ifndef SARV_CPU_HZ
#define SARV_CPU_HZ         847457627u
#endif

static inline void sarv_uart_putc(uint8_t c) {
    SARV_UART_DATA = c;
}

static inline uint8_t sarv_uart_getc(void) {
    while (!(SARV_UART_STATUS & SARV_UART_RX_READY)) {
    }
    return (uint8_t)SARV_UART_DATA;
}

// 64-bit mtime
static inline uint64_t sarv_mtime(void) {
    uint32_t hi, lo;
    do {
        hi = SARV_MTIME_HI;
        lo = SARV_MTIME_LO;
    } while (hi != SARV_MTIME_HI);
    return ((uint64_t)hi << 32) | lo;
}

__attribute__((noreturn)) static inline void sarv_exit(void) {
    for (;;) {
        SARV_REG32(SARV_SIMEND_ADDR) = 1;
    }
}

#endif // SARV_SOC_H
