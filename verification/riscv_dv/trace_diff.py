#!/usr/bin/env python3
"""Compare a saved SARV riscv-dv run against Spike up to successful tohost.

Usage:
    python3 verification/riscv_dv/trace_diff.py <run-directory>

The directory must contain spike.out and dut.out. Spike may contain instructions
from the success loop after tohost; they are ignored. The DUT trace is not cut at
TB_PASS because the final pipelined GPR write can be printed immediately after it.
"""

import sys
from pathlib import Path

from trace_utils import (
    TraceError,
    check_dut_completion,
    compare_writes,
    format_mismatch,
    parse_int,
    read_rtl_writes,
    read_spike_writes,
)


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)

    run_dir = Path(sys.argv[1]).resolve()
    spike_path = run_dir / "spike.out"
    dut_path = run_dir / "dut.out"
    if not spike_path.is_file() or not dut_path.is_file():
        print("ERROR: run directory must contain spike.out and dut.out")
        return 2

    try:
        dut_log = dut_path.read_text(errors="replace")
        # The initial line and the runtime line both include the programmed address.
        import re
        match = re.search(r"\bTB_TOHOST:\s*address\s*=\s*(0x[0-9a-fA-F]+)", dut_log)
        if not match:
            raise TraceError("DUT log has no TB_TOHOST address report")
        tohost = parse_int(match.group(1))
        check_dut_completion(dut_path, tohost)
        spike_writes, completion = read_spike_writes(spike_path, tohost)
        rtl_writes = read_rtl_writes(dut_path)
    except (OSError, TraceError, ValueError) as exc:
        print("ERROR: %s" % exc)
        return 2

    value, pc, insn = completion
    print("tohost: 0x%08x = 0x%08x at Spike pc=%s insn=%s" %
          (tohost, value, pc, insn))
    print("GPR writes through completion: Spike=%d SARV=%d" %
          (len(spike_writes), len(rtl_writes)))

    mismatch, reason = compare_writes(spike_writes, rtl_writes)
    if mismatch is not None:
        print("MISMATCH: %s" % reason)
        print("\n".join(format_mismatch(spike_writes, rtl_writes, mismatch)))
        return 1

    if value != 1:
        print("FAIL: Spike tohost value is 0x%08x, not success value 1" % value)
        return 1

    print("PASS: Spike and SARV GPR traces match through successful tohost.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
