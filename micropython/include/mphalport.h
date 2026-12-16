// =============================================================================
// Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created       : 2026-12-16
// Description   : MicroPython HAL interface.
// Project       : MicroPython on SARV
// =============================================================================

#include <stdint.h>
#include "py/mpconfig.h"
#include "sarv_soc.h"

// Without a UART receive interrupt, Ctrl-C cannot stop running code.
static inline void mp_hal_set_interrupt_char(char c) {
    (void)c;
}

mp_uint_t mp_hal_ticks_ms(void);
mp_uint_t mp_hal_ticks_us(void);
mp_uint_t mp_hal_ticks_cpu(void);
void mp_hal_delay_ms(mp_uint_t ms);
void mp_hal_delay_us(mp_uint_t us);
