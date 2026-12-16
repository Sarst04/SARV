# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Numeric operation tests.
# Project       : MicroPython on SARV
# =============================================================================
# Integer and float arithmetic. The core has a multiplier but no divider: division runs in
# software, so the quotient/remainder identity is checked for many operands.


def check(name, cond):
    print("PASS" if cond else "FAIL", name)


def divmod_ok():
    for a in (-2147483648, -100000, -7, -1, 0, 1, 7, 99999, 2147483647):
        for b in (-65537, -7, -1, 1, 3, 10, 2147483647):
            q, r = divmod(a, b)
            if q * b + r != a or abs(r) >= abs(b) or (r != 0 and (r < 0) != (b < 0)):
                return False
    return True


check("divmod", divmod_ok())
check("floor division", (-7 // 2, 7 // -2, -7 // -2, 7 // 2) == (-4, -4, 3, 3))
check("modulo", (-7 % 3, 7 % -3, -7 % -3, 7 % 3) == (2, -2, -1, 1))

check("small multiply", 46341 * 46341 == 2147488281 and -46341 * 46341 == -2147488281)
check("shifts", (1 << 31, -1 >> 5, 0x80000000 >> 31, 5 << 0) == (2147483648, -1, 1, 5))
check("bit ops", (0xF0F0 & 0xFF00, 0xF0F0 | 0x0F0F, 0xF0F0 ^ 0xFFFF, ~0xF0) == (0xF000, 0xFFFF, 0x0F0F, -241))
check("rotate", ((0x12345678 << 8) | (0x12345678 >> 24)) & 0xFFFFFFFF == 0x34567812)
check("int bytes", (0x01020304).to_bytes(4, "big") == b"\x01\x02\x03\x04"
      and int.from_bytes(b"\x01\x02\x03\x04", "little") == 0x04030201)
check("int format", ("%x" % 255, "{:b}".format(10), hex(-255), oct(8), bin(5)) == ("ff", "1010", "-0xff", "0o10", "0b101"))

f = 1
for i in range(1, 40):
    f *= i
check("bigint factorial", f == 20397882081197443358640281739902897356800000000)
for i in range(1, 40):
    f //= i
check("bigint division", f == 1)
check("bigint pow", 3 ** 80 == 147808829414345923316083210206383297601)
check("bigint pow mod", pow(7, 1000, 1000003) == 281952)
check("bigint str", int("123456789012345678901234567890") + 1 == 123456789012345678901234567891)

check("float basic", abs(sum(1.0 / i for i in range(1, 100)) - 5.17737) < 1e-3)
check("float repr", repr(1 / 3) == "0.33333334" and str(2.5) == "2.5")
check("float to int", int(3.99) == 3 and int(-3.99) == -3 and round(2.5) == 2 and round(3.5) == 4)

import math

check("math", abs(math.sqrt(2) - 1.41421356) < 1e-6 and abs(math.sin(math.pi / 6) - 0.5) < 1e-5)
check("math floor", (math.floor(-1.5), math.ceil(-1.5), math.fmod(7, 3)) == (-2, -1, 1.0))
check("math inf", math.isinf(1e30 * 1e30) and math.isnan(float("nan")))
