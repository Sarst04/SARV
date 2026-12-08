"""Random differential test: generate programs, run them on Spike (golden model) and on the RTL
simulator, compare the signatures.

Run by `make random`; options come from the environment (see the Makefile header):
  CROSS ISA SPIKE TB BUILD_DIR SEEDS SEED0 NINSTR NOCSR KEEP JOBS [DUT_TIMEOUT SIM_TICKS]
"""
import os
import shutil
import subprocess
import sys
import atexit
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import lib                      # noqa: E402
from gen_random import generate  # noqa: E402

E = os.environ
CROSS, ISA, SPIKE, TB = E["CROSS"], E["ISA"], E["SPIKE"], E["TB"]
BUILD = Path(E["BUILD_DIR"]) / "random"
SEEDS, SEED0 = int(E.get("SEEDS", 200)), int(E.get("SEED0", 1))
NINSTR, NOCSR, KEEP = int(E.get("NINSTR", 300)), E.get("NOCSR", "0") == "1", E.get("KEEP", "0") == "1"
DUT_TIMEOUT, SIM_TICKS = int(E.get("DUT_TIMEOUT", 120)), int(E.get("SIM_TICKS", 20000000))
JOBS = lib.cpu_jobs()
SIG_WORDS = 128

PASS, MISMATCH, ERROR = "pass", "mismatch", "error"

def read_words(path):
    try:
        return Path(path).read_text().split()
    except OSError:
        return []


def run_seed(seed):
    """Returns (status, message lines)."""
    d = BUILD / ("seed%d" % seed)
    shutil.rmtree(d, ignore_errors=True)
    (d / "sim").mkdir(parents=True)
    (d / "test.S").write_text(generate(seed, NINSTR, NOCSR))

    cc = [CROSS + "gcc", "-march=" + ISA, "-mabi=ilp32", "-nostdlib", "-nostartfiles"]
    for name, ld in (("dut", "dut.ld"), ("spike", "spike.ld")):
        r = subprocess.run(cc + ["-T", str(HERE / ld), "test.S", "-o", name + ".elf"],
                           cwd=d, capture_output=True, text=True)
        if r.returncode:
            (d / "asm.err").write_text(r.stderr)
            return ERROR, ["seed%d: assemble error (see %s/asm.err)" % (seed, d)]
    lib.elf_to_rom_hex(CROSS, str(d / "dut.elf"), str(d / "sim" / "instruction.hex"), [".init", ".text"])

    try:
        with open(d / "spike.out", "w") as f:
            subprocess.run([SPIKE, "--isa=" + ISA, "-m0x80000000:0x20000", "--pc=0x80010000",
                            "+signature=spike_sig.txt", "+signature-granularity=4", "spike.elf"],
                           cwd=d, stdout=f, stderr=subprocess.STDOUT, timeout=60)
    except subprocess.TimeoutExpired:
        pass
    spike = read_words(d / "spike_sig.txt")
    if not spike:
        return ERROR, ["seed%d: Spike produced no signature (see %s/spike.out)" % (seed, d)]

    try:
        with open(d / "dut.out", "w") as f:
            subprocess.run([TB, "+sig=dut_sig.txt", "+timeout=%d" % SIM_TICKS],
                           cwd=d, stdout=f, stderr=subprocess.STDOUT, timeout=DUT_TIMEOUT)
    except subprocess.TimeoutExpired:
        return ERROR, ["seed%d: RTL simulation exceeded %ds (see %s/dut.out)" % (seed, DUT_TIMEOUT, d)]
    if "TB_TIMEOUT" in (d / "dut.out").read_text(errors="replace"):
        return ERROR, ["seed%d: RTL watchdog timeout (see %s/dut.out)" % (seed, d)]
    dut = read_words(d / "dut_sig.txt")
    if not dut:
        return ERROR, ["seed%d: RTL produced no signature (see %s/dut.out)" % (seed, d)]

    bad = [(i, s, r) for i, (s, r) in enumerate(zip(spike[:SIG_WORDS], dut)) if s != r]
    if not bad:
        return PASS, []
    msg = ["seed%d: MISMATCH  (word N = register xN; words 0/1/31 = mtval/mcause/mscratch)  dir: %s" % (seed, d)]
    msg += ["    word %3d: spike=%s rtl=%s" % b for b in bad[:8]]
    if len(bad) > 8:
        msg.append("    ... %d differing words" % len(bad))
    return MISMATCH, msg


def main():
    seeds = list(range(SEED0, SEED0 + SEEDS))
    counts = {PASS: 0, MISMATCH: 0, ERROR: 0}
    bad = []
    step = max(1, len(seeds) // 10)
    with ThreadPoolExecutor(max_workers=JOBS) as ex:
        futs = {ex.submit(run_seed, s): s for s in seeds}
        for f in as_completed(futs):
            seed = futs[f]
            status, msg = f.result()
            counts[status] += 1
            done = sum(counts.values())
            if len(seeds) >= 20 and done % step == 0 and done < len(seeds):
                print("  progress: %d/%d seeds done, %d failing" % (done, len(seeds), len(bad) + (status != PASS)), flush=True)
            if status == PASS:
                if not KEEP:
                    shutil.rmtree(BUILD / ("seed%d" % seed), ignore_errors=True)
            else:
                bad.append(seed)
                print("\n".join(msg), flush=True)
    print("random: %d passed, %d mismatched, %d errors  (seeds %d..%d, %d blocks, nocsr=%d, jobs=%d)" % (
        counts[PASS], counts[MISMATCH], counts[ERROR], SEED0, SEED0 + SEEDS - 1, NINSTR, NOCSR, JOBS))
    if bad:
        print("failing seeds: %s   (re-run one: make random SEED0=<n> SEEDS=1 KEEP=1)" % " ".join(map(str, sorted(bad))))
    return 1 if bad else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    finally:
        if sys.stdin.isatty():
            os.system("stty sane")