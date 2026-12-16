// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : MicroPython port configuration.
// Project       : MicroPython on SARV
// =============================================================================

#include <stdint.h>
#include <alloca.h>
#include "sarv_soc.h"

// Features
#define MICROPY_CONFIG_ROM_LEVEL            (MICROPY_CONFIG_ROM_LEVEL_EXTRA_FEATURES)

#define MICROPY_ENABLE_COMPILER             (1)
#define MICROPY_ENABLE_GC                   (1)
#define MICROPY_STACK_CHECK                 (1)
#define MICROPY_ENABLE_SOURCE_LINE          (1)
#define MICROPY_ERROR_REPORTING             (MICROPY_ERROR_REPORTING_NORMAL)
#define MICROPY_LONGINT_IMPL                (MICROPY_LONGINT_IMPL_MPZ)
#define MICROPY_FLOAT_IMPL                  (MICROPY_FLOAT_IMPL_FLOAT)
#define MICROPY_ALLOC_PATH_MAX              (128)

// 1-byte string hashes make dicts with hundreds of str keys very slow
#define MICROPY_QSTR_BYTES_IN_HASH          (2)

// REPL
#define MICROPY_HELPER_REPL                 (1)
// auto-indent would double the indentation of pasted code, so leave it off
#define MICROPY_REPL_AUTO_INDENT            (0)
#define MICROPY_REPL_EMACS_KEYS             (1)
#define MICROPY_PY_BUILTINS_HELP            (1)
#define MICROPY_PY_BUILTINS_HELP_TEXT       sarv_help_text
#define MICROPY_PY_BUILTINS_HELP_MODULES    (1)

// Modules
#define MICROPY_PY_TIME                     (1)
#define MICROPY_PY_RANDOM_SEED_INIT_FUNC    ((uint32_t)SARV_MTIME_LO)
#define MICROPY_PY_UCTYPES                  (1)
#define MICROPY_PY_MICROPYTHON_MEM_INFO     (1)
#define MICROPY_PY_SYS_PLATFORM             "sarv"

#define MICROPY_PY_MACHINE                  (1)
#define MICROPY_PY_MACHINE_RESET            (1)
#define MICROPY_PY_MACHINE_SIGNAL           (0)     // needs machine.Pin
#define MICROPY_PY_MACHINE_INCLUDEFILE      "sarv_machine.h"
#define MICROPY_PY_MACHINE_EXTRA_GLOBALS \
    { MP_ROM_QSTR(MP_QSTR_freq), MP_ROM_PTR(&sarv_machine_freq_obj) }, \
    { MP_ROM_QSTR(MP_QSTR_PWRON_RESET), MP_ROM_INT(1) },

// Board
#define MICROPY_HW_BOARD_NAME               "SARV-SoC"
#define MICROPY_HW_MCU_NAME                 "SARV RV32I"

typedef intptr_t    mp_int_t;
typedef uintptr_t   mp_uint_t;
typedef long        mp_off_t;

#define MP_SSIZE_MAX (0x7fffffff)

#define MP_STATE_PORT MP_STATE_VM
