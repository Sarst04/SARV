#!/usr/bin/env python3
# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Check supported ISA instructions.
# Project       : MicroPython on SARV
# =============================================================================
# Fail if the firmware contains instructions the SARV core does not implement.
# SARV has no divider (Zmmul only) and no floating point unit. A library built for another
# multilib (for example rv32im) can silently contain such instructions; they would only
# fault when executed. Usage: check_isa.py <objdump> <elf>

import re
import subprocess
import sys

FORBIDDEN = re.compile(r"^(div|divu|rem|remu|"
                       r"f(lw|sw|ld|sd|add|sub|mul|div|sqrt|min|max|cvt|eq|lt|le|class|mv|sgnj|madd|msub|nmadd|nmsub)[.a-z0-9]*|"
                       r"c\.f(lw|sw|ld|sd)[a-z]*)$")


def main():
    objdump, elf = sys.argv[1:3]
    out = subprocess.run([objdump, "-d", "-M", "no-aliases", elf],
                         capture_output=True, text=True, check=True).stdout
    func = "?"
    bad = []
    for line in out.splitlines():
        m = re.match(r"^[0-9a-f]+ <(.+)>:$", line)
        if m:
            func = m.group(1)
            continue
        fields = line.split("\t")
        if len(fields) >= 3 and FORBIDDEN.match(fields[2].strip()):
            bad.append((fields[0].strip().rstrip(":"), func, fields[2].strip()))
    if bad:
        print("ERROR: the firmware contains instructions SARV does not implement:")
        for addr, func, mnem in bad[:20]:
            print(f"  {addr}: {mnem:8s} in {func}")
        if len(bad) > 20:
            print(f"  ... and {len(bad) - 20} more")
        print("Probably libc/libm/libgcc come from a multilib that is not plain rv32i/ilp32.")
        sys.exit(1)
    print("ISA check passed (no div/rem/float instructions)")


if __name__ == "__main__":
    main()
