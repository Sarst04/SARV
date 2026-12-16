// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : Bare-metal platform stubs.
// Project       : MicroPython on SARV
// =============================================================================
// Stubs for what a bare-metal SoC without filesystem does not have.
#include <errno.h>
#include <stddef.h>
#include "py/builtin.h"
#include "py/lexer.h"
#include "py/mperrno.h"
#include "py/runtime.h"
#include "sarv_soc.h"

static void print_fatal(const char *msg) {
    while (*msg) {
        sarv_uart_putc((uint8_t)*msg++);
    }
}

// No filesystem
mp_lexer_t *mp_lexer_new_from_file(qstr filename) {
    mp_raise_OSError(MP_ENOENT);
}

mp_import_stat_t mp_import_stat(const char *path) {
    return MP_IMPORT_STAT_NO_EXIST;
}

static mp_obj_t sarv_open(size_t n_args, const mp_obj_t *args, mp_map_t *kwargs) {
    mp_raise_OSError(MP_ENOENT);
}
MP_DEFINE_CONST_FUN_OBJ_KW(mp_builtin_open_obj, 1, sarv_open);

// Fatal errors
void nlr_jump_fail(void *val) {
    print_fatal("\r\nFATAL: uncaught exception (nlr)\r\n");
    sarv_exit();
}

void __assert_func(const char *file, int line, const char *func, const char *expr) {
    print_fatal("\r\nFATAL: assertion failed\r\n");
    sarv_exit();
}

// C library glue
// newlib's allocator asks for memory here. MicroPython has its own GC heap: refuse.
void *_sbrk(ptrdiff_t incr) {
    (void)incr;
    errno = ENOMEM;
    return (void *)-1;
}
