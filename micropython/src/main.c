// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : Firmware entry and REPL.
// Project       : MicroPython on SARV
// =============================================================================
// MicroPython port for the SARV core: startup and REPL.
#include "py/gc.h"
#include "py/runtime.h"
#include "py/stackctrl.h"
#include "shared/runtime/gchelper.h"
#include "shared/runtime/pyexec.h"
#include "sarv_soc.h"

// from linker/sarv.ld
extern char _heap_start[], _heap_end[], _stack_bottom[], _stack_top[];

const char sarv_help_text[] =
    "Welcome to MicroPython on the SARV RISC-V core!\n"
    "\n"
    "Control commands:\n"
    "  Ctrl-D  exit (ends the simulation)\n"
    "  Ctrl-E  paste mode, finish with Ctrl-D\n"
    "\n"
    "Modules: help('modules')\n"
    "Hardware: import machine; machine.mem32[0x80000000]\n"
    "Time: import time; time.ticks_ms()\n";

int main(void) {
    mp_stack_set_top(_stack_top);
    mp_stack_set_limit(_stack_top - _stack_bottom - 1024);
    gc_init(_heap_start, _heap_end);
    mp_init();

    for (;;) {
        if (pyexec_mode_kind == PYEXEC_MODE_RAW_REPL) {
            if (pyexec_raw_repl() != 0) {
                break;
            }
        } else if (pyexec_friendly_repl() != 0) {
            break;
        }
    }

    mp_deinit();
    sarv_exit();
}

void gc_collect(void) {
    gc_collect_start();
    gc_helper_collect_regs_and_stack();
    gc_collect_end();
}
