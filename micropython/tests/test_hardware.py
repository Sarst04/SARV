# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : SoC hardware tests.
# Project       : MicroPython on SARV
# =============================================================================
# SoC hardware seen from Python: time (CLINT mtime), machine (memory access, idle), uctypes.
import time
import machine
import uctypes

RAM = 0x80000000


def check(name, cond):
    print("PASS" if cond else "FAIL", name)

# Time
t0 = time.ticks_us()
t1 = time.ticks_us()
check("ticks_us advances", time.ticks_diff(t1, t0) >= 0)

start = time.ticks_us()
time.sleep_us(500)
el = time.ticks_diff(time.ticks_us(), start)
check("sleep_us", 500 <= el < 700)

start = time.ticks_ms()
time.sleep_ms(2)
el = time.ticks_diff(time.ticks_ms(), start)
check("sleep_ms", 2 <= el <= 3)

c0 = time.ticks_cpu()
c1 = time.ticks_cpu()
check("ticks_cpu counts cycles", 0 < time.ticks_diff(c1, c0) < 50000)

check("ticks_diff", time.ticks_diff(10, 0) == 10 and time.ticks_diff(0, 10) == -10
      and time.ticks_diff(100, 90) == 10 and time.ticks_diff(5, 1000) == -995)

period = 1 << 30
check("ticks_diff wraps", time.ticks_diff(5, period - 5) == 10 and time.ticks_diff(period - 5, 5) == -10)
check("ticks_add wraps", time.ticks_add(period - 1, 3) == 2)

# mtime counts clocks, machine.freq() is the clock: both clocks agree
f = machine.freq()
us0, cy0 = time.ticks_us(), time.ticks_cpu()
time.sleep_us(2000)
us1, cy1 = time.ticks_us(), time.ticks_cpu()
cycles_per_us = time.ticks_diff(cy1, cy0) / time.ticks_diff(us1, us0)
check("freq matches the cycle counter", abs(cycles_per_us - f / 1e6) / (f / 1e6) < 0.02)

# Machine
buf = bytearray(16)
addr = uctypes.addressof(buf)
check("buffer is in RAM", RAM <= addr < RAM + 256 * 1024)

machine.mem32[addr] = 0x11223344
check("mem32", machine.mem32[addr] == 0x11223344)
check("little endian", buf[0] == 0x44 and buf[3] == 0x11)
machine.mem8[addr + 4] = 0xAB
machine.mem16[addr + 6] = 0xCDEF
check("mem8/mem16", buf[4] == 0xAB and machine.mem16[addr + 6] == 0xCDEF and buf[6] == 0xEF)
# machine.mem32 returns a signed value when bit 31 is set (upstream behaviour): mask it
check("mem32 reads bytes", machine.mem32[addr + 4] & 0xFFFFFFFF == 0xCDEF00AB)

machine.idle()
check("idle returns", True)
check("reset cause", machine.reset_cause() == machine.PWRON_RESET)

# uctypes
layout = {"a": uctypes.UINT8 | 0, "b": uctypes.UINT16 | 2, "c": uctypes.UINT32 | 4}
s = uctypes.struct(addr, layout, uctypes.LITTLE_ENDIAN)
s.a, s.b, s.c = 1, 0x0203, 0x04050607
check("uctypes struct", buf[0] == 1 and buf[2] == 3 and buf[3] == 2 and machine.mem32[addr + 4] == 0x04050607)

# UART is output only for the program; the CLINT registers are readable
lo = machine.mem32[0xFFF4BFF8]
check("mtime is readable", time.ticks_diff(machine.mem32[0xFFF4BFF8], lo) > 0)
