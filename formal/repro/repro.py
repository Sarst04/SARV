#!/usr/bin/env python3
################################################################################
# File       : repro.py
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-23
# Description:
#   Programs that reproduce the findings in simulation.
#
# Revisions:
#   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
################################################################################

"""Reproduce the riscv-formal findings in simulation (needs iverilog).

Each program is run on the unmodified RTL in hw/rtl/SARV and its result is
compared with what the ISA requires.
"""
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
RTL = sorted((HERE.parents[1] / "hw" / "rtl" / "SARV").rglob("*.v"))


def i_type(op, f3, rd, rs1, imm):
    return (imm & 0xFFF) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def addi(rd, rs1, imm):   return i_type(0x13, 0, rd, rs1, imm)
def jalr(rd, rs1, imm):   return i_type(0x67, 0, rd, rs1, imm)
def csrr(rd, csr):        return i_type(0x73, 2, rd, 0, csr)
def csrw(csr, rs1):       return i_type(0x73, 1, 0, rs1, csr)


def sw(rs2, imm):
    return (imm >> 5) << 25 | rs2 << 20 | 2 << 12 | (imm & 31) << 7 | 0x23


def jal(rd, off):
    return ((off >> 20 & 1) << 31 | (off >> 1 & 0x3FF) << 21 | (off >> 11 & 1) << 20 |
            (off >> 12 & 0xFF) << 12 | rd << 7 | 0x6F)


def beq(rs1, rs2, off):
    return ((off >> 12 & 1) << 31 | (off >> 5 & 0x3F) << 25 | rs2 << 20 | rs1 << 15 |
            (off >> 1 & 0xF) << 8 | (off >> 11 & 1) << 7 | 0x63)


def sub(rd, rs1, rs2):    return 0x40000033 | rs2 << 20 | rs1 << 15 | rd << 7


NOP = addi(0, 0, 0)
MTVEC, MCYCLE, MINSTRET = 0x305, 0xB00, 0xB02
RA, T0, T1, T2, A0, X24 = 1, 5, 6, 7, 10, 24
RESULT, DONE = 0x400, 0x7FC


def run(vvp, program):
    """program: {address: word}. Returns [(address, value, cycle)] of the stores."""
    with tempfile.TemporaryDirectory() as tmp:
        mem = bytearray(4096)
        for addr, word in program.items():
            mem[addr:addr + 4] = word.to_bytes(4, "little")
        Path(tmp, "prog.hex").write_text("".join(f"{b:02x}\n" for b in mem))
        out = subprocess.run(["vvp", str(vvp)], cwd=tmp, capture_output=True, text=True, check=True).stdout
    return [tuple(map(int, line.split()[1:])) for line in out.splitlines() if line.startswith("store")]


def linear(words, base=0):
    return {base + 4 * i: w for i, w in enumerate(words)}


def result(vvp, program):
    return dict((a, v) for a, v, _ in run(vvp, program)).get(RESULT)


def ret_with_offset(vvp):
    """call f; f does `jalr x0, 4(ra)`: it must skip the instruction after the call."""
    p = linear([jal(RA, 0x40), addi(A0, A0, 1), sw(A0, RESULT), sw(0, DONE)])
    p.update(linear([NOP] * 6 + [jalr(0, RA, 4)], 0x40))
    return 0, result(vvp, p)


def mcycle_read(vvp):
    """Two back-to-back `csrr mcycle` differ by 1."""
    p = linear([NOP] * 4 + [csrr(T0, MCYCLE), csrr(T1, MCYCLE), sub(T2, T1, T0), sw(T2, RESULT), sw(0, DONE)])
    return 1, result(vvp, p)


def minstret_in_flight(vvp):
    """minstret read after 10 instructions is 10: older ones still in M..W count too."""
    p = linear([NOP] * 10 + [csrr(T0, MINSTRET), sw(T0, RESULT), sw(0, DONE)])
    return 10, result(vvp, p)


def minstret_count(vvp, middle):
    head = [addi(T2, 0, 0), addi(T0, 0, 0), csrw(MTVEC, T0)]
    body = [csrr(T0, MINSTRET)] + [NOP] * 6 + [middle] + [NOP] * 6 + [csrr(T1, MINSTRET)]
    after_middle = 4 * (len(head) + 8)
    head[1] = addi(T0, 0, after_middle)          # a trap in `middle` just carries on
    return result(vvp, linear(head + body + [NOP] * 4 + [sub(T2, T1, T0), sw(T2, RESULT), sw(0, DONE)]))


def minstret_trap(vvp):
    """A trapping instruction does not retire: one count less than with a nop."""
    with_nop = minstret_count(vvp, NOP)
    with_trap = minstret_count(vvp, 0)           # all-zero word: illegal instruction
    return with_nop - 1, with_trap


def unimplemented_csr(vvp):
    """Reading CSR 0x5ff must trap to the handler (result 1)."""
    p = linear([addi(T0, 0, 0x40), csrw(MTVEC, T0), NOP, NOP, csrr(A0, 0x5FF), sw(0, RESULT), sw(0, DONE)])
    p.update(linear([addi(T1, 0, 1), sw(T1, RESULT), sw(0, DONE)], 0x40))
    return 1, result(vvp, p)


def reserved_ebreak(vvp):
    """ebreak with rd=x24 is reserved; if it traps, x24 must keep its value."""
    p = linear([addi(T0, 0, 0x40), csrw(MTVEC, T0), addi(X24, 0, 0x123), NOP, NOP, NOP,
                0x00100073 | X24 << 7, sw(0, DONE)])
    p.update(linear([NOP] * 4 + [sw(X24, RESULT), sw(0, DONE)], 0x40))
    return 0x123, result(vvp, p)


def fence_cycles(vvp):
    """A plain `fence` (iorw,iorw) should cost a few cycles, like a nop."""
    def gap(middle):
        stores = run(vvp, linear([NOP] * 3 + [sw(0, RESULT), middle, sw(0, RESULT + 4), sw(0, DONE)]))
        return stores[1][2] - stores[0][2]
    return gap(NOP), gap(0x0FF0000F)


def stale_btb(vvp):
    """Overwrite a taken branch with `addi a0,a0,1` and run it again (no fence.i exists)."""
    new = addi(A0, A0, 1)
    main = [
        i_type(0x03, 2, T0, 0, 0x200),           # 0x00  lw   t0, new instruction
        jal(0, 0x100 - 0x04),                    # 0x04  first pass: branch is taken
    ]
    p = linear(main)
    p[0x200] = new
    p.update(linear([
        beq(0, 0, 0x20),                         # 0x100 -> 0x120 (patched later)
        sw(A0, RESULT),                          # 0x104 correct second pass
        sw(0, DONE),                             # 0x108
    ], 0x100))
    p.update(linear([
        sw(T0, 0x100),                           # 0x120 patch the branch
        NOP, NOP, NOP,
        addi(T1, T1, 1),                         # 0x130
        addi(T2, 0, 1),
        beq(T1, T2, 0x100 - 0x138),              # 0x138 go back once
        sw(T2, RESULT + 4),                      # 0x13c reached only via the stale target
        sw(0, DONE),
    ], 0x120))
    return 1, result(vvp, p)


CASES = [ret_with_offset, mcycle_read, minstret_in_flight, minstret_trap, unimplemented_csr, reserved_ebreak,
         fence_cycles, stale_btb]


def main():
    with tempfile.TemporaryDirectory() as tmp:
        vvp = Path(tmp, "tb.vvp")
        subprocess.run(["iverilog", "-g2012", "-o", str(vvp), str(HERE / "tb.sv"), *map(str, RTL)], check=True)
        for case in CASES:
            expected, got = case(vvp)
            verdict = "ok " if expected == got else "BUG"
            print(f"{verdict} {case.__name__:18} expected {expected}, got {got}\n      {case.__doc__}")


if __name__ == "__main__":
    main()
