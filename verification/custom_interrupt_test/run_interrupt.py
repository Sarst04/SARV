"""Directed interrupt tests: assemble each tests/*.S, run it on the RTL simulator, read its verdict.

The tests are self-checking (no Spike): the program compares what the core did (mcause, mepc, mstatus,
ordering, timing, checksums ...) with what the RISC-V privileged spec requires and writes PASS/FAIL plus the
id of the failing check into the signature window.  The testbench injects the external interrupt pins on
request of the program (see the "interrupt injector" in tb/tb_verif.v); MTI comes from the CLINT model.

Run by `make interrupt`; options come from the environment (see the Makefile header):
  CROSS TB BUILD_DIR IRQ_ISA IRQ_ONLY IRQ_SIM_TICKS KEEP JOBS
"""
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import lib  # noqa: E402

E = os.environ
CROSS, TB = E["CROSS"], E["TB"]
ISA = E.get("IRQ_ISA") or "rv32imc_zicsr"
BUILD = Path(E["BUILD_DIR"]) / "interrupt"
ONLY = E.get("IRQ_ONLY", "").split()
SIM_TICKS = int(E.get("IRQ_SIM_TICKS") or 8000000)
DUT_TIMEOUT = int(E.get("DUT_TIMEOUT") or 300)
KEEP = E.get("KEEP", "0") == "1"
LD = HERE.parent / "custom_random_test" / "dut.ld"
JOBS = lib.cpu_jobs()

PASS_MAGIC, FAIL_MAGIC = 0x600D600D, 0xBAD0BAD0
PASS, FAIL, ERROR = "pass", "FAIL", "error"


def check_source(src, check_id):
    """The source line of `CHECK... <id>,` (the check that failed), for the report."""
    pat = re.compile(r"^\s*(CHECK\w*|WAIT_COUNT)\s+(0x[0-9a-fA-F]+|\d+)\b")
    for n, line in enumerate(src.read_text().splitlines(), 1):
        m = pat.match(line)
        if m and int(m.group(2), 0) == check_id:
            return "%s:%d: %s" % (src.name, n, line.strip())
    return None


def run_test(src):
    name = src.stem
    d = BUILD / name
    shutil.rmtree(d, ignore_errors=True)
    (d / "sim").mkdir(parents=True)

    cc = [CROSS + "gcc", "-march=" + ISA, "-mabi=ilp32", "-nostdlib", "-nostartfiles",
          "-Wl,--no-warn-rwx-segments", "-I", str(HERE), "-T", str(LD), str(src), "-o", "test.elf"]
    r = subprocess.run(cc, cwd=d, capture_output=True, text=True, stdin=lib.NOSTDIN)
    if r.returncode:
        (d / "asm.err").write_text(r.stderr)
        return name, ERROR, ["assemble error (see %s/asm.err)" % d] + r.stderr.strip().splitlines()[:6]
    lib.elf_to_rom_hex(CROSS, str(d / "test.elf"), str(d / "sim" / "instruction.hex"), [".init", ".text"])

    try:
        with open(d / "dut.out", "w") as f:
            subprocess.run([TB, "+sig=sig.txt", "+timeout=%d" % SIM_TICKS], cwd=d, stdin=lib.NOSTDIN,
                           stdout=f, stderr=subprocess.STDOUT, timeout=DUT_TIMEOUT)
    except subprocess.TimeoutExpired:
        return name, ERROR, ["RTL simulation exceeded %ds (see %s/dut.out)" % (DUT_TIMEOUT, d)]
    out = (d / "dut.out").read_text(errors="replace")
    words = []
    try:
        words = [int(w, 16) for w in (d / "sig.txt").read_text().split()]
    except (OSError, ValueError):
        pass
    if "TB_TIMEOUT" in out:
        msg = ["watchdog: the program never finished (hang, missed interrupt or runaway) (see %s)" % d]
        m = re.search(r"HANG-HINT:\s*(.*?)\s*\*/|HANG-HINT:\s*(.*)", src.read_text())
        if m:
            msg.insert(1, "hint: " + (m.group(1) or m.group(2)).strip())
        return name, FAIL, msg
    if not words:
        return name, ERROR, ["no signature produced (see %s/dut.out)" % d]
    if words[0] == PASS_MAGIC:
        return name, PASS, []
    if words[0] == FAIL_MAGIC:
        cid, exp, got = words[1], words[2], words[3]
        msg = ["check 0x%02x failed: expected 0x%08x, got 0x%08x" % (cid, exp, got)]
        line = check_source(src, cid)
        if line:
            msg.append("    " + line)
        msg.append("    dir: %s" % d)
        return name, FAIL, msg
    return name, FAIL, ["no verdict written (sig[0]=0x%08x); the program ended early (see %s)" % (words[0], d)]


def main():
    lib.protect_terminal()
    tests = sorted((HERE / "tests").glob("*.S"))
    if ONLY:
        tests = [t for t in tests if any(o in t.stem for o in ONLY)]
    if not tests:
        print("interrupt: no tests selected")
        return 1
    counts = {PASS: 0, FAIL: 0, ERROR: 0}
    results = {}
    with ThreadPoolExecutor(max_workers=JOBS) as ex:
        futs = [ex.submit(run_test, t) for t in tests]
        for f in as_completed(futs):
            name, status, msg = f.result()
            results[name] = (status, msg)
            counts[status] += 1
    for name in sorted(results):
        status, msg = results[name]
        print("  %-5s %s" % (status, name))
        for line in msg:
            print("        " + line)
        if status == PASS and not KEEP:
            shutil.rmtree(BUILD / name, ignore_errors=True)
    print("interrupt: %d passed, %d failed, %d errors  (%d tests, isa=%s)" % (
        counts[PASS], counts[FAIL], counts[ERROR], len(tests), ISA))
    return 1 if counts[FAIL] or counts[ERROR] else 0


if __name__ == "__main__":
    sys.exit(main())
