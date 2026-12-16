// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : MicroPython HAL implementation.
// Project       : MicroPython on SARV
// =============================================================================
// HAL: console, time.
#include "py/mphal.h"
#include "py/stream.h"
#include "sarv_soc.h"

#define CYCLES_PER_MS   (SARV_CPU_HZ / 1000u)
#define CYCLES_PER_US   ((SARV_CPU_HZ + 500000u) / 1000000u)

// console
int mp_hal_stdin_rx_chr(void) {
    uint8_t c = sarv_uart_getc();
    return c == '\n' ? '\r' : c;    // the REPL expects CR
}

mp_uint_t mp_hal_stdout_tx_strn(const char *str, size_t len) {
    for (size_t i = 0; i < len; ++i) {
        sarv_uart_putc((uint8_t)str[i]);
    }
    return len;
}

// The simulated UART blocks inside a read until input arrives (see hw/models/Uart/uart.v),
// so there is no "not ready" state to report: input and output are always "ready".
uintptr_t mp_hal_stdio_poll(uintptr_t poll_flags) {
    return poll_flags & (MP_STREAM_POLL_RD | MP_STREAM_POLL_WR);
}

// time
// Results are truncated to 32 bits; time.ticks_*() wraps them at its own period.
mp_uint_t mp_hal_ticks_ms(void) {
    return (mp_uint_t)(sarv_mtime() / CYCLES_PER_MS);
}

mp_uint_t mp_hal_ticks_us(void) {
    return (mp_uint_t)(sarv_mtime() / CYCLES_PER_US);
}

mp_uint_t mp_hal_ticks_cpu(void) {
    return (mp_uint_t)SARV_MTIME_LO;
}

void mp_hal_delay_ms(mp_uint_t ms) {
    uint64_t end = sarv_mtime() + (uint64_t)ms * CYCLES_PER_MS;
    while (sarv_mtime() < end) {
    }
}

void mp_hal_delay_us(mp_uint_t us) {
    uint64_t end = sarv_mtime() + (uint64_t)us * CYCLES_PER_US;
    while (sarv_mtime() < end) {
    }
}
