"""riscv-arch-test through RISCOF: SARV RTL (DUT) vs Spike (reference), signature comparison.

Run by `make arch-test`.  Steps: clone the suite if needed -> riscof testlist -> filter -> riscof run
-> summary.  Environment (set by the Makefile):
  BUILD_DIR CROSS SPIKE SARV_TB ARCH_TEST_DIR [ARCH_TEST_TAG ARCH_SUITES ARCH_EXCLUDE ARCH_ONLY SPIKE_ISA JOBS]
"""
import collections
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import lib  # noqa: E402

E = os.environ
BUILD = Path(E["BUILD_DIR"]) / "arch_test"
WORK = BUILD / "work"
ARCH_DIR = Path(E["ARCH_TEST_DIR"])
TAG = E.get("ARCH_TEST_TAG", "3.10.0")
SUITES = E.get("ARCH_SUITES", "I M B C Zicond privilege").split()
EXCLUDE = E.get("ARCH_EXCLUDE", "div divu rem remu cebreak ebreak").split()
ONLY = E.get("ARCH_ONLY", "").split()


def sh(cmd, log=None, cwd=HERE):
    if log:
        with open(log, "w") as f:
            return subprocess.run(cmd, cwd=cwd, stdin=lib.NOSTDIN, stdout=f, stderr=subprocess.STDOUT).returncode
    return subprocess.run(cmd, cwd=cwd, stdin=lib.NOSTDIN).returncode


def spike_supports(spike, isa):
    try:
        r = subprocess.run([spike, "--isa=" + isa, "/nonexistent.elf"], stdin=lib.NOSTDIN,
                           capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return True     # cannot tell: let the real run report the problem
    return "unsupported extension" not in r.stdout + r.stderr and "bad --isa" not in r.stdout + r.stderr


def select_tests(src, dst):
    tests = yaml.safe_load(open(src))
    kept = {}
    for path, entry in tests.items():
        suite = path.split("/rv32i_m/")[1].split("/")[0]
        name = os.path.basename(path)
        base = re.sub(r"(-\d+)?\.S$", "", name)
        if (SUITES and suite not in SUITES) or base in EXCLUDE or name in EXCLUDE or (ONLY and base not in ONLY):
            continue
        kept[path] = entry
    yaml.safe_dump(kept, open(dst, "w"), default_flow_style=False)
    print("arch-test: %d tests selected, %d filtered out" % (len(kept), len(tests) - len(kept)))
    return len(kept)


def tail(path, n=12):
    try:
        lines = [l.rstrip() for l in open(path, errors="replace").read().splitlines() if l.strip()]
    except OSError:
        return []
    return lines[-n:]


def summarize(log):
    text = re.sub(r"\x1b\[[0-9;]*m", "", open(log, errors="replace").read())
    res = []
    for line in text.splitlines():
        m = re.search(r"\|\s*(\S+\.S)\s*:\s*\S+\s*:\s*(Passed|Failed)", line)
        if m:
            res.append((m.group(1), m.group(2)))
    if not res:
        print("arch-test: no results found - RISCOF did not finish, see %s" % log)
        print("\n".join(l for l in text.splitlines() if "ERROR" in l or "Error" in l)[-1500:])
        return 1

    suite_of = lambda p: p.split("/rv32i_m/")[1].split("/")[0]
    per = collections.OrderedDict()
    failed = []
    for p, st in res:
        per.setdefault(suite_of(p), [0, 0])[0 if st == "Passed" else 1] += 1
        if st == "Failed":
            failed.append(p)
    for s, (ok, bad) in per.items():
        print("  %-8s %3d passed, %d failed" % (s, ok, bad))

    nosig = []  # RTL/Spike produced no signature at all
    for p in failed:
        suite, name = suite_of(p), os.path.basename(p)
        d = WORK / suite / "src" / name
        try:
            dut = (d / "dut" / "DUT-sarv.signature").read_text().split()
            ref = (d / "ref" / "Reference-spike.signature").read_text().split()
        except OSError:
            dut, ref = [], []
        if not dut or not ref:
            nosig.append((suite, name, d, bool(dut)))
            continue
        print("FAIL  %s/%s   (dir: %s)" % (suite, name, d))
        bad = [(i, r, u) for i, (r, u) in enumerate(zip(ref, dut)) if r != u]
        if len(ref) != len(dut):
            print("      signature length differs: spike=%d words, rtl=%d words" % (len(ref), len(dut)))
        for i, r, u in bad[:4]:
            print("      word %4d: spike=%s rtl=%s" % (i, r, u))
        if len(bad) > 4:
            print("      ... %d differing words" % len(bad))

    if nosig:
        print("\n%d failing test(s) produced NO signature (a build or simulation error, not a result mismatch):" % len(nosig))
        for suite, name, d, _ in nosig[:6]:
            print("  %s/%s  (dir: %s)" % (suite, name, d))
        if len(nosig) > 6:
            print("  ... and %d more" % (len(nosig) - 6))
        suite, name, d, has_dut = nosig[0]
        side = "dut" if not has_dut else "ref"
        print("Logs of the first one (%s side), in %s/%s/ :" % ("RTL" if side == "dut" else "Spike", d, side))
        for f in ("compile.log", "run_dut.log" if side == "dut" else "run_spike.log", "sim.log"):
            t = tail(d / side / f)
            if t:
                print("  --- %s ---" % f)
                for l in t:
                    print("  " + l)

    npass = sum(1 for _, s in res if s == "Passed")
    print("arch-test: %d passed, %d failed (%d tests)" % (npass, len(failed), len(res)))
    return 1 if failed else 0


def main():
    lib.protect_terminal()
    if not shutil.which("riscof"):
        print("riscof not found: pip install riscof")
        return 1
    if not (ARCH_DIR / "riscv-test-suite").is_dir():
        print("cloning riscv-arch-test %s into %s ..." % (TAG, ARCH_DIR))
        if sh(["git", "clone", "--quiet", "--depth", "1", "--branch", TAG,
               "https://github.com/riscv-non-isa/riscv-arch-test.git", str(ARCH_DIR)]):
            print("git clone failed (network?); or set ARCH_TEST_DIR to an existing riscv-arch-test 3.x checkout")
            return 1
    suite = str(ARCH_DIR / "riscv-test-suite" / "rv32i_m")
    envdir = str(ARCH_DIR / "riscv-test-suite" / "env")

    isa = os.environ.setdefault("SPIKE_ISA", "rv32imac_zicsr_zba_zbb_zbc_zbs_zicond_zca_zcb_zicclsm")
    if "zicclsm" in isa and not spike_supports(E["SPIKE"], isa):
        os.environ["SPIKE_ISA"] = isa.replace("_zicclsm", "")
        os.environ.setdefault("SPIKE_ARGS", "--misaligned")
        print("arch-test: this Spike does not know Zicclsm; using --misaligned instead", flush=True)
    os.environ["JOBS"] = str(lib.cpu_jobs())

    shutil.rmtree(WORK, ignore_errors=True)
    BUILD.mkdir(parents=True, exist_ok=True)
    if sh(["riscof", "testlist", "--config", "config.ini", "--suite", suite, "--env", envdir,
           "--work-dir", str(WORK)], log=BUILD / "testlist.log"):
        print("riscof testlist failed, see %s" % (BUILD / "testlist.log"))
        return 1
    if not select_tests(WORK / "test_list.yaml", BUILD / "test_list.yaml"):
        print("no tests selected (check ARCH_SUITES / ARCH_EXCLUDE / ARCH_ONLY)")
        return 1
    ntests = len(yaml.safe_load(open(BUILD / "test_list.yaml")))
    print("arch-test: running %d tests on Spike and the RTL (%s parallel jobs); log: %s"
          % (ntests, os.environ["JOBS"], BUILD / "run.log"), flush=True)
    with open(BUILD / "run.log", "w") as logf:
        proc = subprocess.Popen(["riscof", "run", "--config", "config.ini", "--suite", suite, "--env", envdir,
                                 "--work-dir", str(WORK), "--testfile", str(BUILD / "test_list.yaml"),
                                 "--no-browser", "--no-clean"], cwd=HERE, stdin=lib.NOSTDIN, stdout=logf, stderr=subprocess.STDOUT)
        last = -1
        while proc.poll() is None:
            time.sleep(5)
            done = sum(1 for _ in WORK.glob("*/src/*/*/*.signature"))   # one per test and side (Spike + RTL)
            if done != last and proc.poll() is None:
                print("  progress: %d/%d signatures" % (done, 2 * ntests), flush=True)
                last = done
    return summarize(BUILD / "run.log")


if __name__ == "__main__":
    sys.exit(main())
