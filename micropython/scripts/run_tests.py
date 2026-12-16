#!/usr/bin/env python3
# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Run simulator tests.
# Project       : MicroPython on SARV
# =============================================================================
# Run MicroPython tests in the SARV simulator, in parallel.
# A test prints "PASS <name>" or "FAIL <name>" lines. It passes when it prints
# at least one PASS, no FAIL, and exits without a Python exception.


import argparse
import concurrent.futures
import glob
import os
import sys
import time
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
TESTS_DIR = SCRIPT_DIR.parent / "tests"

sys.path.insert(0, str(SCRIPT_DIR))
import sarv_run  # noqa: E402


def run_one(path, timeout, sim, hexfile):
    with open(path, encoding="utf-8") as f:
        source = f.read()

    out, err = [], []
    t0 = time.time()
    status, reason = sarv_run.run_script(
        source, timeout, out=out.append, err=err.append, sim=sim, hexfile=hexfile
    )

    output = b"".join(out).decode(errors="replace")
    errtext = b"".join(err).decode(errors="replace")
    lines = output.splitlines()
    passed = [line[5:] for line in lines if line.startswith("PASS ")]
    failed = [line[5:] for line in lines if line.startswith("FAIL ")]
    ok = status == 0 and not failed and bool(passed) and not errtext.strip()

    return {
        "path": str(path),
        "ok": ok,
        "status": status,
        "reason": reason,
        "passed": passed,
        "failed": failed,
        "text": output,
        "err": errtext,
        "secs": time.time() - t0,
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("tests", nargs="*", help="test files (default: tests/test_*.py)")
    ap.add_argument("-j", "--jobs", type=int, default=os.cpu_count() or 2)
    ap.add_argument("--timeout", type=float, default=900)
    ap.add_argument("-v", "--verbose", action="store_true")
    ap.add_argument("--sim", required=True, help="path to SARV simulator")
    ap.add_argument("--hex", required=True, dest="hexfile", help="path to firmware HEX")
    args = ap.parse_args()

    sim = str(Path(args.sim).resolve())
    hexfile = str(Path(args.hexfile).resolve())

    files = [Path(p).resolve() for p in args.tests] if args.tests else [
        Path(p).resolve() for p in sorted(glob.glob(str(TESTS_DIR / "test_*.py")))
    ]
    if not files:
        print("no tests found")
        return 2

    try:
        sarv_run.check_files(sim, hexfile)
    except sarv_run.SimError as exc:
        print(f"run_tests: {exc}")
        return 2

    start = time.time()
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        futures = {
            pool.submit(run_one, path, args.timeout, sim, hexfile): path
            for path in files
        }
        for future in concurrent.futures.as_completed(futures):
            result = future.result()
            results.append(result)
            name = os.path.basename(result["path"])
            mark = "ok  " if result["ok"] else "FAIL"
            print(
                f"{mark} {name:24s} {len(result['passed']):3d} passed "
                f"{len(result['failed']):2d} failed {result['secs']:6.1f} s",
                flush=True,
            )

    bad = [result for result in results if not result["ok"]]
    for result in sorted(results, key=lambda item: item["path"]):
        if result["ok"] and not args.verbose:
            continue
        print(f"\n--- {os.path.basename(result['path'])} " + "-" * 40)
        print(result["text"].rstrip())
        if result["err"].strip():
            print("[error output]\n" + result["err"].rstrip())
        if not result["ok"] and result["status"] not in (0, 1):
            print(f"[{result['reason']}]")

    total_pass = sum(len(result["passed"]) for result in results)
    total_fail = sum(len(result["failed"]) for result in results)
    print(
        f"\n{total_pass} checks passed, {total_fail} failed, "
        f"{len(bad)} of {len(results)} files not ok ({time.time() - start:.0f} s)"
    )
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
