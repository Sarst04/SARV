// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : SARV machine module support.
// Project       : MicroPython on SARV
// =============================================================================
// Port part of the machine module, included by extmod/modmachine.c.

// machine.mem8/mem16/mem32 come from extmod/machine_mem.c.
#include "sarv_soc.h"

// pause (Zihintpause): stall the core for a short while
static void mp_machine_idle(void) {
    __asm__ volatile (".word 0x0100000f");
}

// The simulation has nothing to reset to: reset ends the simulation.
MP_NORETURN static void mp_machine_reset(void) {
    sarv_exit();
}

static mp_int_t mp_machine_reset_cause(void) {
    return 1;   // PWRON_RESET
}

static mp_obj_t sarv_machine_freq(void) {
    return mp_obj_new_int_from_uint(SARV_CPU_HZ);
}

static MP_DEFINE_CONST_FUN_OBJ_0(sarv_machine_freq_obj, sarv_machine_freq);
