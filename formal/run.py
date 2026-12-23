#!/usr/bin/env python3
################################################################################
# File       : run.py
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-23
# Description:
#   Runs the jobs in parallel and writes the report.
#
# Revisions:
#   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
################################################################################

"""Run the generated SARV riscv-formal jobs and write build/report.md.

  run.py                    all checks
  run.py insn_add reg pc_   only jobs whose name starts with one of these words
  run.py -j 8 --timeout 3600 ...
"""
import argparse
import concurrent.futures as cf
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
CHECKS = HERE / "build" / "riscv-formal" / "cores" / "sarv" / "checks"
# The generated jobs say "expect pass,fail", so sby exits 0 for both: the
# verdict has to be read from its last line.
VERDICT = re.compile(r"DONE \((\w+), rc=")


def run(job, timeout):
    start = time.time()
    with open(CHECKS / f"{job}.out", "w") as log:
        proc = subprocess.Popen(["sby", "-f", f"{job}.sby"], cwd=CHECKS, stdout=log,
                                stderr=subprocess.STDOUT, start_new_session=True)
        try:
            proc.wait(timeout=timeout)
            verdicts = VERDICT.findall((CHECKS / f"{job}.out").read_text())
            result = verdicts[-1] if verdicts else "ERROR"
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()
            result = "TIMEOUT"
    return job, result, int(time.time() - start)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("patterns", nargs="*")
    ap.add_argument("-j", type=int, default=os.cpu_count())
    ap.add_argument("--timeout", type=int, default=1800, help="seconds per job")
    args = ap.parse_args()

    jobs = sorted(p.stem for p in CHECKS.glob("*.sby"))
    # instruction checks last: the consistency checks find pipeline bugs sooner
    jobs.sort(key=lambda j: j.startswith("insn_"))
    if args.patterns:
        jobs = [j for p in args.patterns for j in jobs if j.startswith(p)]
    if not jobs:
        sys.exit("no matching jobs (run prepare.py first?)")

    results = []
    with cf.ThreadPoolExecutor(args.j) as pool:
        for fut in cf.as_completed([pool.submit(run, j, args.timeout) for j in jobs]):
            results.append(fut.result())
            job, result, secs = results[-1]
            print(f"[{len(results):3}/{len(jobs)}] {result:7} {job} ({secs}s)", flush=True)
            rows = "".join(f"| {j} | {r} | {s} |\n" for j, r, s in sorted(results))
            (HERE / "build" / "report.md").write_text("| check | result | seconds |\n|---|---|---|\n" + rows)

    bad = [r for r in results if r[1] != "PASS"]
    print(f"{len(results) - len(bad)}/{len(results)} passed")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
