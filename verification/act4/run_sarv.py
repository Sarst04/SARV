#!/usr/bin/env python3
"""Run one ACT4 self-checking ELF on the SARV RTL (Verilator).  Usage:  run_sarv.py [options] <elf>

This is the `run_cmd.txt` command of the SARV ACT4 config.  The ELF is split by load address:

  * segments below 0x8000_0000 -> instruction ROM image  (<run dir>/sim/instruction.hex, read by the RTL model)
  * segments at/above it       -> data RAM preload       (<run dir>/ram.hex, +dmem= of tb_verif.v)

The framework's own console output (UART, 0x1000_0000) goes to stdout; run_tests.py looks for the
"RVCP-SUMMARY: TEST PASSED/FAILED" line in it.  Exit status is 0 only if the simulator ran to its end
address and the ELF reported PASSED.

Environment:  SARV_ACT_TB  simulator binary (default: <build>/obj_act4/tb, built by `make act4`)
              SARV_ACT_TICKS  simulation watchdog in clock ticks (2 ticks = 1 clock; default 20,000,000)
"""
import argparse
import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

RAM_BASE = 0x80000000
HERE = Path(__file__).resolve().parent
DEFAULT_TB = HERE.parent / "build" / "obj_act4" / "tb"


def load_segments(elf):
    """[(paddr, bytes)] of the PT_LOAD segments of a little-endian ELF32."""
    d = Path(elf).read_bytes()
    if d[:4] != b"\x7fELF" or d[4] != 1 or d[5] != 1:
        raise SystemExit("%s is not a little-endian ELF32" % elf)
    phoff, = struct.unpack_from("<I", d, 28)
    phentsize, phnum = struct.unpack_from("<HH", d, 42)
    segs = []
    for i in range(phnum):
        p_type, p_off, _vaddr, p_paddr, p_filesz, _memsz = struct.unpack_from("<6I", d, phoff + i * phentsize)
        if p_type == 1 and p_filesz:            # PT_LOAD with file contents (.bss needs no image: memory resets to 0)
            segs.append((p_paddr, d[p_off:p_off + p_filesz]))
    return segs


def write_hex(path, image):
    """$readmemh text: '@00000000' then 16 bytes per line."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w") as f:
        f.write("@00000000\n")
        for i in range(0, len(image), 16):
            f.write(" ".join("%02X" % b for b in image[i:i + 16]) + "\n")


def build_images(elf, run_dir):
    rom, ram = bytearray(), bytearray()
    for addr, data in load_segments(elf):
        if addr >= RAM_BASE:
            off, img = addr - RAM_BASE, ram
        else:
            off, img = addr, rom
        if len(img) < off + len(data):
            img.extend(b"\0" * (off + len(data) - len(img)))
        img[off:off + len(data)] = data
    write_hex(run_dir / "sim" / "instruction.hex", rom)
    if ram:
        write_hex(run_dir / "ram.hex", ram)
    return len(rom), len(ram)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--elf", action="store_true", help="accepted for compatibility with other run_cmd.txt files")
    ap.add_argument("--keep", action="store_true", help="keep the run directory of a passing test")
    ap.add_argument("--timeout", type=int, default=int(os.environ.get("SARV_ACT_WALL", "900")),
                    help="wall-clock limit in seconds")
    ap.add_argument("elf")
    a = ap.parse_args()

    elf = Path(a.elf).resolve()
    tb = Path(os.environ.get("SARV_ACT_TB", DEFAULT_TB))
    ticks = os.environ.get("SARV_ACT_TICKS", "20000000")
    if not elf.is_file():
        print("run_sarv.py: no such ELF: %s" % elf, file=sys.stderr)
        return 2
    if not tb.is_file():
        print("run_sarv.py: simulator %s not found (run `make act4` or `make act4-build`)" % tb, file=sys.stderr)
        return 2

    run_dir = elf.with_suffix(".sarvrun")
    shutil.rmtree(run_dir, ignore_errors=True)
    rom_bytes, ram_bytes = build_images(elf, run_dir)

    cmd = [str(tb), "+timeout=" + ticks]
    if ram_bytes:
        cmd.append("+dmem=ram.hex")
    try:
        r = subprocess.run(cmd, cwd=run_dir, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, timeout=a.timeout)
        out, rc = r.stdout.decode(errors="replace"), r.returncode
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode(errors="replace") + "\nrun_sarv.py: wall-clock limit of %d s exceeded\n" % a.timeout
        rc = 124
    sys.stdout.write(out)

    ended = "Simulation ended by write to end address" in out
    passed = re.search(r'RVCP-SUMMARY: TEST PASSED', out) is not None
    if "TB_TIMEOUT" in out:
        print("run_sarv.py: simulator watchdog expired (%s ticks); the test did not finish" % ticks, file=sys.stderr)
    elif not ended and rc == 0:
        print("run_sarv.py: simulation stopped without reaching the end address", file=sys.stderr)
    ok = rc == 0 and ended and passed
    if ok and not a.keep:
        shutil.rmtree(run_dir, ignore_errors=True)
    else:
        print("run_sarv.py: run directory kept in %s" % run_dir, file=sys.stderr)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
