"""Run one arch test ELF on the SARV RTL testbench:  run_dut.py ELF SIGNATURE_FILE
(run from the test's work directory).  Builds the ROM image, runs the simulator and dumps
[begin_signature, end_signature) to SIGNATURE_FILE.   Env: CROSS, SARV_TB, [SIM_TICKS]
"""
import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
import lib  # noqa: E402


def main():
    elf, sig = sys.argv[1], sys.argv[2]
    cross, tb = os.environ["CROSS"], os.environ["SARV_TB"]
    ticks = os.environ.get("SIM_TICKS", "100000000")

    # ROM image = .text.init + .text + initial .data image (load addresses, all inside ROM)
    lib.elf_to_rom_hex(cross, elf, "sim/instruction.hex", [".text.init", ".text", ".data"])
    beg, end = lib.elf_symbol(cross, elf, "begin_signature"), lib.elf_symbol(cross, elf, "end_signature")
    if not beg or not end:
        print("ERROR: no begin_signature/end_signature symbol in %s" % elf, file=sys.stderr)
        return 2

    try:
        with open("sim.log", "w") as f:
            subprocess.run([tb, "+sig=" + sig, "+sig_begin=" + beg, "+sig_end=" + end, "+timeout=" + ticks],
                           stdout=f, stderr=subprocess.STDOUT, timeout=600)
    except subprocess.TimeoutExpired:
        print("RTL simulation exceeded the 600 s wall-clock limit", file=sys.stderr)
    # RISCOF aborts the whole run if a signature is missing: always leave one (a short/wrong one just fails the test)
    if not os.path.exists(sig):
        Path(sig).touch()
    if "TB_TIMEOUT" in Path("sim.log").read_text(errors="replace"):
        print("RTL watchdog timeout (partial signature kept)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
