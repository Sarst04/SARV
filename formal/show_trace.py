#!/usr/bin/env python3
################################################################################
# File       : show_trace.py
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-23
# Description:
#   Prints the retired instructions of a counterexample.
#
# Revisions:
#   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
################################################################################

"""Print the instructions retired in a counterexample.

  show_trace.py <check>            e.g. show_trace.py pc_fwd_ch0
  show_trace.py <check> -s a,b     also print these signals (suffix match) every cycle
"""
import argparse
import re
from pathlib import Path

CHECKS = Path(__file__).resolve().parent / "build" / "riscv-formal" / "cores" / "sarv" / "checks"


def read_vcd(path):
    names, scope, values, samples = {}, [], {}, []
    with open(path) as f:
        for line in f:
            t = line.split()
            if not t:
                continue
            if t[0] == "$scope":
                scope.append(t[2])
            elif t[0] == "$upscope":
                scope.pop()
            elif t[0] == "$var":
                names.setdefault(".".join(scope + [t[4].lstrip("\\")]), t[3])
            elif t[0].startswith("#"):
                if int(t[0][1:]) % 10 == 0 and values:
                    samples.append(dict(values))
            elif t[0][0] == "b":
                values[t[1]] = t[0][1:]
            elif t[0][0] in "01xz" and len(t) == 1:
                values[t[0][1:]] = t[0][0]
    samples.append(dict(values))
    return names, samples


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("check")
    ap.add_argument("-s", "--signals", default="")
    args = ap.parse_args()
    job = CHECKS / args.check
    names, samples = read_vcd(job / "engine_0" / "trace.vcd")

    def find(suffix):
        hits = sorted((n for n in names if n == suffix or n.endswith("." + suffix)), key=len)
        return names[hits[0]] if hits else None

    def get(sample, suffix):
        v = sample.get(find(suffix), "0")
        return int(re.sub("[xz]", "0", v), 2)

    for line in (CHECKS / f"{args.check}.out").read_text().splitlines():
        if "Assert failed" in line:
            print(line.split("engine_0: ")[1])
    extra = [s for s in args.signals.split(",") if s]
    for cycle, s in enumerate(samples):
        out = f"c{cycle:2}"
        if get(s, "rvfi_valid"):
            out += (f" #{get(s, 'rvfi_order')} pc={get(s, 'rvfi_pc_rdata'):08x}->{get(s, 'rvfi_pc_wdata'):08x}"
                    f" insn={get(s, 'rvfi_insn'):08x} mode={get(s, 'rvfi_mode')}"
                    f"{' TRAP' if get(s, 'rvfi_trap') else ''}{' INTR' if get(s, 'rvfi_intr') else ''}"
                    f" x{get(s, 'rvfi_rs1_addr')}={get(s, 'rvfi_rs1_rdata'):x}"
                    f" x{get(s, 'rvfi_rs2_addr')}={get(s, 'rvfi_rs2_rdata'):x}"
                    f" -> x{get(s, 'rvfi_rd_addr')}={get(s, 'rvfi_rd_wdata'):x}")
            if get(s, "rvfi_mem_rmask") or get(s, "rvfi_mem_wmask"):
                out += (f" mem[{get(s, 'rvfi_mem_addr'):x}] r={get(s, 'rvfi_mem_rmask'):x}:{get(s, 'rvfi_mem_rdata'):x}"
                        f" w={get(s, 'rvfi_mem_wmask'):x}:{get(s, 'rvfi_mem_wdata'):x}")
        if extra:
            out += " | " + " ".join(f"{x}={get(s, x):x}" for x in extra)
        print(out)


if __name__ == "__main__":
    main()
