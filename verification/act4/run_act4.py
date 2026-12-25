#!/usr/bin/env python3
"""Run the ACT4 ELFs of SARV on the RTL, record every result, and summarise.

    run_act4.py run    --workdir W [--jobs N] [--filter SUBSTR] [--budget SECONDS] [--rerun]
    run_act4.py report --workdir W [--known known_issues.yaml]

`run` executes verification/act4/run_sarv.py on each ELF below <W>/<config>/elfs and stores the outcome in
<W>/<config>/results.json.  Tests that already have a result are skipped (unless --rerun; results older than the
simulator binary are discarded, so an RTL change is always re-simulated) and --budget stops
scheduling new tests after that many seconds, so a long run can be resumed by invoking the command again.

`report` prints the pass/fail table.  Failures listed in known_issues.yaml are shown as XFAIL (a known, documented
deviation of the RTL or of the SoC model) and do not fail the run; a listed test that passes is XPASS and is
reported so that the entry can be removed.  Exit status: 0 if every test passed or is an XFAIL, 1 otherwise.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUNNER = HERE / "run_sarv.py"


def config_dir(workdir):
    dirs = [d for d in Path(workdir).iterdir() if (d / "elfs").is_dir()]
    if len(dirs) != 1:
        sys.exit("expected exactly one <config>/elfs below %s, found %d" % (workdir, len(dirs)))
    return dirs[0]


def run_one(elf, timeout):
    t0 = time.time()
    try:
        r = subprocess.run([sys.executable, str(RUNNER), str(elf)], stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        out = r.stdout.decode(errors="replace")
        rc = r.returncode
    except subprocess.TimeoutExpired as e:
        out, rc = (e.stdout or b"").decode(errors="replace"), 124
    if rc == 0:
        status = "pass"
    elif "TB_TIMEOUT" in out or rc == 124:
        status = "timeout"
    elif "TEST FAILED" in out:
        status = "fail"
    else:
        status = "error"
    detail = ""
    m = re.search(r'RVCP: Test Info: (.*)', out)
    if m:
        detail = m.group(1).strip()
        for key in ("Instruction", "Bad Value", "Expected Value"):
            mm = re.search(r'RVCP: %s:\s*(\S+)' % key, out)
            if mm:
                detail += "; %s %s" % (key, mm.group(1))
    elif status != "pass":
        detail = " ".join(out.strip().splitlines()[-1:])
    return {"status": status, "detail": detail, "seconds": round(time.time() - t0, 1)}


def cmd_run(a):
    cfg = config_dir(a.workdir)
    rpath = cfg / "results.json"
    results = {} if a.rerun or not rpath.exists() else json.loads(rpath.read_text())
    # Results are only valid for the simulator (RTL) that produced them: drop them when the simulator was rebuilt
    tb = Path(os.environ.get("SARV_ACT_TB", HERE.parent / "build" / "obj_act4" / "tb"))
    if results and tb.is_file() and tb.stat().st_mtime > rpath.stat().st_mtime:
        print("the simulator %s is newer than %s: discarding the old results" % (tb.name, rpath.name))
        results = {}
    elfs = sorted(p for p in (cfg / "elfs").rglob("*.elf") if not a.filter or a.filter in str(p))
    todo = [p for p in elfs if str(p.relative_to(cfg / "elfs")) not in results]
    print("%d ELFs selected, %d already have results, %d to run" % (len(elfs), len(elfs) - len(todo), len(todo)))
    deadline = time.time() + a.budget if a.budget else None

    def work(p):
        if deadline and time.time() > deadline:
            return p, None
        return p, run_one(p, a.timeout)

    skipped = 0
    with ThreadPoolExecutor(a.jobs) as ex:
        for p, res in ex.map(work, todo):
            if res is None:
                skipped += 1
                continue
            results[str(p.relative_to(cfg / "elfs"))] = res
            if res["status"] != "pass":
                print("  %-8s %s  %s" % (res["status"].upper(), p.name, res["detail"]))
            rpath.write_text(json.dumps(results, indent=1, sort_keys=True))
    rpath.write_text(json.dumps(results, indent=1, sort_keys=True))
    if skipped:
        print("budget exhausted: %d tests not run yet; run the command again to continue" % skipped)
    return 0


def load_known(path):
    """known_issues.yaml: a tiny subset of YAML ('- test: <elf name glob prefix>' / 'reason: ...') parsed by hand
    so the runner has no dependency."""
    known, cur = [], None
    if path and Path(path).is_file():
        for line in Path(path).read_text().splitlines():
            m = re.match(r'\s*-\s*test:\s*(\S+)', line)
            if m:
                cur = {"test": m.group(1), "reason": ""}
                known.append(cur)
                continue
            m = re.match(r'\s+reason:\s*(.*)', line)
            if m and cur:
                cur["reason"] = m.group(1).strip().strip('"')
    return known


def cmd_report(a):
    cfg = config_dir(a.workdir)
    results = json.loads((cfg / "results.json").read_text())
    total = len(list((cfg / "elfs").rglob("*.elf")))
    known = load_known(a.known)

    def known_reason(name):
        base = Path(name).name
        for k in known:
            if re.fullmatch(k["test"].replace("*", ".*"), base) or base.startswith(k["test"]):
                return k["reason"] or "known issue"
        return None

    groups, counts = {}, {"pass": 0, "fail": 0, "xfail": 0, "xpass": 0}
    unexpected = []
    for name, r in sorted(results.items()):
        suite = Path(name).parent.name
        kr = known_reason(name)
        if r["status"] == "pass":
            k = "xpass" if kr else "pass"
        else:
            k = "xfail" if kr else "fail"
            if k == "fail":
                unexpected.append((name, r))
        counts[k] += 1
        groups.setdefault(suite, {"pass": 0, "fail": 0, "xfail": 0, "xpass": 0})[k] += 1
    print("%-16s %5s %5s %5s %5s" % ("suite", "pass", "fail", "xfail", "xpass"))
    for s, c in sorted(groups.items()):
        print("%-16s %5d %5d %5d %5d" % (s, c["pass"], c["fail"], c["xfail"], c["xpass"]))
    print("-" * 40)
    print("%-16s %5d %5d %5d %5d   (%d of %d ELFs have a result)" % (
        "total", counts["pass"], counts["fail"], counts["xfail"], counts["xpass"], len(results), total))
    for name, r in unexpected:
        print("FAIL %-60s %s" % (name, r["detail"]))
    return 1 if unexpected or len(results) < total else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run")
    r.add_argument("--workdir", required=True)
    r.add_argument("--jobs", type=int, default=1)
    r.add_argument("--timeout", type=int, default=120, help="wall-clock seconds per test")
    r.add_argument("--budget", type=int, default=0, help="stop starting new tests after this many seconds (0 = no limit)")
    r.add_argument("--filter", default="")
    r.add_argument("--rerun", action="store_true")
    r.set_defaults(fn=cmd_run)
    p = sub.add_parser("report")
    p.add_argument("--workdir", required=True)
    p.add_argument("--known", default=str(HERE / "known_issues.yaml"))
    p.set_defaults(fn=cmd_report)
    a = ap.parse_args()
    sys.exit(a.fn(a))


if __name__ == "__main__":
    main()
