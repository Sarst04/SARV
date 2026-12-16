// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : Trap reporting handler.
// Project       : MicroPython on SARV
// =============================================================================
// Fatal trap report. MicroPython never enables interrupts or handles exceptions,
// so any trap means a bug (or an instruction the core does not implement).
#include <stdint.h>
#include "sarv_soc.h"

static void puts_(const char *s) {
    while (*s) {
        sarv_uart_putc((uint8_t)*s++);
    }
}

static void put_hex(uint32_t v) {
    puts_("0x");
    for (int i = 28; i >= 0; i -= 4) {
        sarv_uart_putc((uint8_t)"0123456789abcdef"[(v >> i) & 15]);
    }
}

static const char *cause_name(uint32_t cause) {
    switch (cause) {
        case 0:  return "instruction address misaligned";
        case 1:  return "instruction access fault";
        case 2:  return "illegal instruction";
        case 3:  return "breakpoint";
        case 4:  return "load address misaligned";
        case 5:  return "load access fault";
        case 6:  return "store address misaligned";
        case 7:  return "store access fault";
        case 8:  return "ecall from U-mode";
        case 9:  return "ecall from S-mode";
        case 11: return "ecall from M-mode";
        default: return "unknown";
    }
}

// called from the trap vector in startup.S
void sarv_trap_report(uint32_t cause, uint32_t epc, uint32_t tval) {
    puts_("\r\nTRAP: ");
    if (cause & 0x80000000u) {
        puts_("interrupt");
    } else {
        puts_(cause_name(cause));
    }
    puts_("\r\n  mcause=");
    put_hex(cause);
    puts_(" mepc=");
    put_hex(epc);
    puts_(" mtval=");
    put_hex(tval);
    puts_("\r\n");
    sarv_exit();
}
