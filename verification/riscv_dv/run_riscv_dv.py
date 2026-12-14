"""Run riscv-dv generated programs on Spike and SARV, then compare GPR write traces.

This deliberately reuses SARV's working simulation contract:
  * instruction image: sim/instruction.hex, generated from the ELF .text section
  * data image:         sim/data.hex, loaded by tb_verif.v with +dmem
  * start PC:           0x00000000 on both Spike and SARV
  * completion:         riscv-dv tohost store, monitored by tb_verif.v
"""
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

from trace_utils import (
    TraceError, check_dut_completion, compare_writes, find_unsupported_access_fault,
    format_mismatch, last_writes, parse_int, read_hex_image, read_irq_summary, read_rtl_writes,
    read_signature_words, read_spike_stores, run_spike_until_tohost, spike_memory_window,
)

HERE = Path(__file__).resolve().parent
VER_DIR = HERE.parent
sys.path.insert(0, str(VER_DIR))
import lib  # noqa: E402

E = os.environ
CROSS = E["CROSS"]
SPIKE = E["SPIKE"]
TB = E.get("DV_TB") or E["TB"]
BUILD = Path(E["BUILD_DIR"])
OUT = BUILD / "riscv-dv-run"
DV_DIR = Path(E.get("DV_DIR") or BUILD / "riscv-dv")
DV_REF = E.get("DV_REF", "")
DV_VENV_PYTHON = BUILD / "riscv-dv-venv" / "bin" / "python"
# Prefer the environment created by `make riscv-dv-setup`; an explicit
# DV_PYTHON override still takes precedence.
DV_PYTHON = E.get("DV_PYTHON") or (str(DV_VENV_PYTHON) if DV_VENV_PYTHON.is_file() else sys.executable)
TESTS = E.get("DV_TESTS", "rand arithmetic").split()
ITER = int(E.get("DV_ITER", 10))
SEED0 = int(E.get("DV_SEED0", 1))
NINSTR = int(E.get("DV_INSTR", 500))
KEEP = E.get("KEEP", "0") == "1"
DUT_TIMEOUT = int(E.get("DUT_TIMEOUT", 300))
SIM_TICKS = int(E.get("SIM_TICKS", 50_000_000))
GEN_TIMEOUT = int(E.get("GEN_TIMEOUT", 300))
JOBS = lib.cpu_jobs()
SPIKE_ISA = E.get("DV_SPIKE_ISA", "rv32imc_zicsr_zicclsm")
GCC_ISA = E.get("DV_GCC_ISA", "rv32imc_zicsr")
RAM_BYTES = 70000

COMMON = [
    "--num_of_sub_program=0", "--boot_mode=m", "--no_fence=1", "--no_ebreak=1",
    "--no_wfi=1", "--no_dret=1", "--enable_unaligned_load_store=0",
]
TEST_OPTS = {
    "rand": [],
    "arithmetic": ["--no_branch_jump=1", "--no_load_store=1", "--no_csr_instr=1"],
    "loadstore": ["--no_csr_instr=1", "--disable_compressed_instr=1",
                  "--directed_instr_0=riscv_load_store_rand_instr_stream,10"],
    "branch": ["--no_load_store=1", "--no_csr_instr=1",
               "--directed_instr_0=riscv_jal_instr,10"],
    "hazard": ["--no_csr_instr=1", "--disable_compressed_instr=1", "--directed_instr_0=riscv_int_numeric_corner_stream,10",
               "--directed_instr_1=riscv_load_store_hazard_instr_stream,2"],
}

# Interrupt tests: the same kind of random programs, generated with interrupts enabled (mstatus.MIE/SIE, mie), so
# the riscv-dv trap handler (push all GPRs, read mstatus/mie/mip, clear mip, pop, mret) runs whenever the testbench
# raises an interrupt (+irq_rand).  The programs themselves are interrupt-agnostic, therefore the *final* state
# must equal that of Spike, which sees no interrupt at all.  No random CSR instructions (they could legitimately
# observe mepc/mcause/mip/mstatus at different times), no WFI.
IRQ_COMMON = ["--enable_interrupt=1", "--no_csr_instr=1"]
IRQ_TESTS = {
    "irq":           IRQ_COMMON + [],
    "irq_arith":     IRQ_COMMON + ["--no_branch_jump=1", "--no_load_store=1"],
    "irq_loadstore": IRQ_COMMON + ["--disable_compressed_instr=1",
                                   "--directed_instr_0=riscv_load_store_rand_instr_stream,10"],
    "irq_branch":    IRQ_COMMON + ["--no_load_store=1", "--directed_instr_0=riscv_jal_instr,10"],
    "irq_hazard":    IRQ_COMMON + ["--disable_compressed_instr=1", "--directed_instr_0=riscv_int_numeric_corner_stream,10",
                                   "--directed_instr_1=riscv_load_store_hazard_instr_stream,2"],
}
TEST_OPTS.update(IRQ_TESTS)
# Spike must implement S and U mode (--priv=msu) for the irq tests: the generator enables SIE/SPIE as well and mstatus is read back
IRQ_SPIKE_PRIV = E.get("DV_IRQ_SPIKE_PRIV", "msu")
IRQ_GAP = int(E.get("DV_IRQ_GAP", 80))           # minimum clocks between interrupt pulses

PASS, MISMATCH, ERROR, SKIP = "pass", "mismatch", "error", "skipped"
REGS = ["zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2", "s0", "s1",
        "a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7",
        "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10", "s11",
        "t3", "t4", "t5", "t6"]

SPIKE_TIMEOUT = int(E.get("DV_SPIKE_TIMEOUT", 120))


def setup_riscv_dv():
    """Clone the pinned generator if needed and install the SARV pygen target."""
    if not (DV_DIR / "pygen" / "pygen_src").is_dir():
        DV_DIR.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "clone", "https://github.com/chipsalliance/riscv-dv", str(DV_DIR)], check=True)
        if DV_REF:
            subprocess.run(["git", "-C", str(DV_DIR), "checkout", "-q", DV_REF], check=True)
    elif DV_REF:
        head = subprocess.run(["git", "-C", str(DV_DIR), "rev-parse", "HEAD"],
                              check=True, capture_output=True, text=True).stdout.strip()
        if head != DV_REF:
            subprocess.run(["git", "-C", str(DV_DIR), "checkout", "-q", DV_REF], check=True)

    target_parent = DV_DIR / "pygen" / "pygen_src" / "target"
    target = target_parent / "sarv"
    target.mkdir(parents=True, exist_ok=True)
    shutil.copy2(HERE / "target" / "sarv" / "riscv_core_setting.py", target / "riscv_core_setting.py")
    if not (target_parent / "__init__.py").exists():
        (target_parent / "__init__.py").write_text("")
    (target / "__init__.py").touch()

    check = subprocess.run([DV_PYTHON, "-c", "import vsc, pyboolector"],
                           capture_output=True, text=True, stdin=lib.NOSTDIN)
    if check.returncode:
        sys.exit("ERROR: riscv-dv Python environment is missing dependencies.\n"
                 "Run `make riscv-dv-setup` and use DV_PYTHON=$(BUILD)/riscv-dv-venv/bin/python.\n" + check.stderr)


ABI = ["zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2", "s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7",
       "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10", "s11", "t3", "t4", "t5", "t6"]


def clobbered_kernel_sp(asm_text):
    """Line of a generated program that overwrites the register holding riscv-dv's kernel stack pointer, else None.

    The trap handler addresses its register-save area through this register (`la x31, kernel_stack_end` in the
    program header).  pygen's directed jal stream picks its link register without honouring the reserved
    registers, so a program can destroy it: with no interrupt that goes unnoticed (both models then run the
    ecall handler on the same wild stack), but the first interrupt would save the GPRs to a wild address.  Such a
    program is invalid for the interrupt tests.
    """
    match = re.search(r"la\s+x(\d+),\s*kernel_stack_end", asm_text)
    if not match:
        return None
    reg = int(match.group(1))
    names = {"x%d" % reg, ABI[reg]}
    body = asm_text.split("mtvec_handler:")[0]            # the program proper: everything before the trap handlers
    for number, line in enumerate(body.splitlines(), 1):
        insn = re.sub(r"^\s*[\w.$]+:\s*", "", line.split("#")[0]).strip()
        parts = insn.replace(",", " ").split()
        if len(parts) >= 2 and parts[0] in ("jal", "jalr", "c.jal", "c.jalr") and parts[1] in names:
            return "line %d: %s" % (number, line.strip())
    return None


def run_one(test, seed):
    name = "%s_s%d" % (test, seed)
    irq = test in IRQ_TESTS
    d = OUT / name
    shutil.rmtree(d, ignore_errors=True)
    sim = d / "sim"
    sim.mkdir(parents=True)

    # 1. Generate one assembly test with upstream riscv-dv pygen.
    cmd = [DV_PYTHON, "pygen/pygen_src/test/riscv_instr_base_test.py",
           "--num_of_tests=1", "--start_idx=0", "--asm_file_name=%s/test" % d,
           "--log_file_name=%s/gen.log" % d, "--target=sarv",
           "--gen_test=riscv_instr_base_test", "--seed=%d" % seed,
           "--instr_cnt=%d" % NINSTR] + COMMON + TEST_OPTS[test] + E.get("DV_GEN_OPTS", "").split()
    try:
        gen = subprocess.run(cmd, cwd=DV_DIR, capture_output=True, text=True,
                             stdin=lib.NOSTDIN, timeout=GEN_TIMEOUT)
    except subprocess.TimeoutExpired as exc:
        (d / "gen.err").write_text("generator timeout\n%s\n%s" % (exc.stdout or "", exc.stderr or ""))
        return ERROR, ["%s: generator timeout (%s)" % (name, d)]
    asm = d / "test_0.S"
    if gen.returncode or not asm.is_file():
        (d / "gen.err").write_text((gen.stdout or "") + (gen.stderr or ""))
        if "SolveFailure" in (gen.stdout or "") + (gen.stderr or ""):
            return SKIP, ["%s: skipped, riscv-dv's constraint solver found no program for this seed" % name]
        return ERROR, ["%s: generator failed; inspect %s/gen.log and gen.err" % (name, d)]

    if irq:
        bad = clobbered_kernel_sp(asm.read_text())
        if bad:
            return SKIP, ["%s: skipped, generated program overwrites the kernel stack pointer (%s)" % (name, bad)]

    # 2. Link ONE ELF for both models: ROM at zero, data RAM at 0x80000000.
    link = subprocess.run(
        [CROSS + "gcc", "-march=" + GCC_ISA, "-mabi=ilp32", "-nostdlib", "-nostartfiles",
         "-Wl,--build-id=none", "-I", str(DV_DIR / "user_extension"),
         "-T", str(HERE / "link.ld"), str(asm), "-o", "test.elf"],
        cwd=d, capture_output=True, text=True, stdin=lib.NOSTDIN)
    if link.returncode:
        (d / "asm.err").write_text(link.stderr)
        if re.search(r"illegal operands `c\.(lw|sw|lwsp|swsp)\b", link.stderr):    # pygen emits out-of-range c.lw/c.sw offsets
            return SKIP, ["%s: skipped, pygen emitted an out-of-range compressed load/store offset" % name]
        if "`la zero," in link.stderr:
            return SKIP, ["%s: pygen emitted an invalid x0 memory base; skipped" % name]
        return ERROR, ["%s: assemble/link failed; inspect %s/asm.err" % (name, d)]

    elf = str(d / "test.elf")
    tohost = lib.elf_symbol(CROSS, elf, "tohost")
    if tohost is None:
        return ERROR, ["%s: linked ELF has no tohost symbol" % name]

    try:
        lib.elf_to_rom_hex(CROSS, elf, str(sim / "instruction.hex"), [".text"])
        data_bytes = lib.elf_to_ram_hex(CROSS, elf, str(sim / "data.hex"), ".data")
    except subprocess.CalledProcessError as exc:
        (d / "image.err").write_text(str(exc))
        return ERROR, ["%s: failed to create ROM/RAM image; inspect %s/image.err" % (name, d)]
    if data_bytes > RAM_BYTES:
        return ERROR, ["%s: .data image is %d bytes; SARV RAM is %d bytes" % (name, data_bytes, RAM_BYTES)]

    # 3. Reference run. Stop Spike at its successful/failing tohost store.
    # Spike normally loops forever after writing tohost=1, so waiting for exit
    # or comparing its complete log is incorrect.
    spike_args = [
        SPIKE, "--isa=" + SPIKE_ISA, "-m0x0:0x20000,0x80000000:0x20000",
        "--no-dm", "--disable-dtb", "--pc=0x0", "--log-commits",
    ] + (["--priv=" + IRQ_SPIKE_PRIV] if irq else []) + ["test.elf"]
    tohost_addr = parse_int(tohost)
    spike_writes, spike_completion, spike_error = run_spike_until_tohost(
        spike_args, cwd=d, spike_path=d / "spike.out", tohost_address=tohost_addr,
        timeout_seconds=SPIKE_TIMEOUT, stdin=lib.NOSTDIN,
    )
    if spike_error:
        return ERROR, ["%s: %s; inspect %s/spike.out" % (name, spike_error, d)]
    if spike_completion is None:
        return ERROR, ["%s: Spike did not reach tohost; inspect %s/spike.out" % (name, d)]
    spike_value, spike_tohost_pc, spike_tohost_insn = spike_completion
    if spike_value != 1:
        return MISMATCH, [
            "%s: Spike reported test failure: tohost=0x%08x at pc=%s insn=%s; dir: %s" %
            (name, spike_value, spike_tohost_pc, spike_tohost_insn, d)
        ]
    if not spike_writes:
        return ERROR, ["%s: no GPR commits parsed before tohost; inspect %s/spike.out" % (name, d)]
    if irq:
        # any instruction of the program proper (between `init` and the trap handlers) that writes the register holding the
        # kernel stack pointer makes the program invalid: pygen's directed streams (jal link, la of a load/store base)
        # ignore the reserved registers, and the interrupt handler would then save the GPRs to a wild address
        kreg = re.search(r"la\s+x(\d+),\s*kernel_stack_end", asm.read_text())
        init_pc, handler_pc = lib.elf_symbol(CROSS, elf, "init"), lib.elf_symbol(CROSS, elf, "mtvec_handler")
        if kreg and init_pc and handler_pc:
            lo, hi = parse_int(init_pc), parse_int(handler_pc)
            for rd, _value, pc, insn in spike_writes:
                if rd == int(kreg.group(1)) and lo <= parse_int(pc) < hi:
                    return SKIP, ["%s: skipped, generated program overwrites the kernel stack pointer (x%d at pc=%s insn=%s)" %
                                  (name, rd, pc, insn)]
    if find_unsupported_access_fault(d / "spike.out", tohost_addr):
        return SKIP, ["%s: Spike encountered an access fault unsupported by this SARV test SoC" % name]

    # 4. RTL run using the same interface as the passing SARV random-test flow.
    dut_cmd = [TB, "+tohost=" + tohost, "+dmem=sim/data.hex", "+timeout=%d" % SIM_TICKS]
    if irq:
        sig_begin = lib.elf_symbol(CROSS, elf, "begin_signature")
        sig_end = lib.elf_symbol(CROSS, elf, "end_signature")
        if sig_begin is None or sig_end is None:
            return ERROR, ["%s: linked ELF has no begin_signature/end_signature" % name]
        # random interrupt pulses, seeded per program; the data pages are dumped for the memory comparison
        dut_cmd += ["+irq_rand=%d" % (seed * 7919 + 13), "+irq_gap=%d" % IRQ_GAP,
                    "+sig=dut_mem.txt", "+sig_begin=" + sig_begin, "+sig_end=" + sig_end]
    try:
        with (d / "dut.out").open("w") as log:
            dut = subprocess.run(
                dut_cmd, cwd=d, stdin=lib.NOSTDIN, stdout=log, stderr=subprocess.STDOUT, timeout=DUT_TIMEOUT)
    except subprocess.TimeoutExpired:
        return ERROR, ["%s: RTL wall-clock timeout; inspect %s/dut.out" % (name, d)]
    try:
        check_dut_completion(d / "dut.out", tohost_addr)
    except TraceError as exc:
        return ERROR, ["%s: %s; inspect %s/dut.out" % (name, exc, d)]

    rtl_writes = read_rtl_writes(d / "dut.out")
    if not rtl_writes:
        return ERROR, ["%s: no RTL GPR write trace found; use the dedicated DV_TB build" % name]

    if irq:
        return compare_final_state(name, d, spike_writes, rtl_writes, tohost_addr, sig_begin, sig_end, data_bytes)

    # 5. Compare GPR writes only through successful completion. Spike is cut
    # exactly at tohost; SARV includes any final pipelined RW monitor record.
    mismatch, reason = compare_writes(spike_writes, rtl_writes)
    if mismatch is None:
        return PASS, ["pass  %s (%d GPR writes; tohost 0x%08x)" % (name, len(spike_writes), tohost_addr)]

    msg = ["%s: GPR TRACE MISMATCH (%s); dir: %s" % (name, reason, d)]
    msg.extend(format_mismatch(spike_writes, rtl_writes, mismatch))
    return MISMATCH, msg


def compare_final_state(name, d, spike_writes, rtl_writes, tohost_addr, sig_begin, sig_end, data_bytes):
    """Interrupt tests: the RTL took interrupts, Spike none -> compare the final GPRs and the data pages."""
    summary = read_irq_summary(d / "dut.out")
    if summary is None:
        return ERROR, ["%s: DUT log has no TB_IRQ summary (is the simulator built from tb_verif.v?)" % name]
    pulses, taken = summary
    problems = []

    spike_regs, rtl_regs = last_writes(spike_writes), last_writes(rtl_writes)
    for rd in range(1, 32):
        sv, rv = spike_regs.get(rd, 0), rtl_regs.get(rd, 0)
        if sv != rv:
            problems.append("x%d (%s): Spike=%08x SARV=%08x" % (rd, REGS[rd], sv, rv))

    begin, end = parse_int(sig_begin), parse_int(sig_end)
    ram_base = 0x80000000
    stores = read_spike_stores(d / "spike.out", tohost_addr)
    expect = spike_memory_window(read_hex_image(d / "sim" / "data.hex"), ram_base, stores, begin, end)
    actual = read_signature_words(d / "dut_mem.txt")
    if len(actual) != len(expect):
        problems.append("data window size differs: Spike %d bytes, SARV %d bytes" % (len(expect), len(actual)))
    else:
        bad = [i for i in range(0, len(expect), 4) if expect[i:i + 4] != actual[i:i + 4]]
        for i in bad[:6]:
            problems.append("memory 0x%08x: Spike=%08x SARV=%08x" % (
                begin + i, int.from_bytes(expect[i:i + 4], "little"), int.from_bytes(actual[i:i + 4], "little")))
        if len(bad) > 6:
            problems.append("... %d more differing words" % (len(bad) - 6))

    if problems:
        msg = ["%s: FINAL STATE MISMATCH after %d interrupts taken (%d pulses); dir: %s" % (name, taken, pulses, d)]
        return MISMATCH, msg + ["    " + p for p in problems]
    if taken == 0:
        return PASS, ["pass  %s (state equal, but NO interrupt was taken: program too short for +irq_gap=%d)" %
                      (name, IRQ_GAP)]
    return PASS, ["pass  %s (%d interrupts taken, %d GPR writes; registers and %d data bytes equal)" %
                  (name, taken, len(rtl_writes), end - begin)]


def main():
    lib.protect_terminal()
    if not Path(TB).is_file():
        sys.exit("ERROR: DV_TB simulator not found: %s (build `make riscv-dv` first)" % TB)
    for test in TESTS:
        if test not in TEST_OPTS:
            sys.exit("unknown DV_TESTS entry '%s' (available: %s)" % (test, " ".join(TEST_OPTS)))
    setup_riscv_dv()
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [(t, s) for t in TESTS for s in range(SEED0, SEED0 + ITER)]
    counts = {PASS: 0, MISMATCH: 0, ERROR: 0, SKIP: 0}
    failed = []
    step = max(1, len(jobs) // 10)
    with ThreadPoolExecutor(max_workers=JOBS) as pool:
        futures = {pool.submit(run_one, t, s): (t, s) for t, s in jobs}
        for future in as_completed(futures):
            t, s = futures[future]
            try:
                status, messages = future.result()
            except Exception as exc:  # report a worker failure without hiding other results
                status, messages = ERROR, ["%s_s%d: unexpected runner exception: %s" % (t, s, exc)]
            counts[status] += 1
            done = sum(counts.values())
            if len(jobs) >= 20 and done % step == 0 and done < len(jobs):
                print("  progress: %d/%d done, %d failing" %
                      (done, len(jobs), counts[MISMATCH] + counts[ERROR]), flush=True)
            if status in (PASS, SKIP) and not KEEP:
                shutil.rmtree(OUT / ("%s_s%d" % (t, s)), ignore_errors=True)
            if status in (MISMATCH, ERROR):
                failed.append("%s:%d" % (t, s))
            if messages:
                print("\n".join(messages), flush=True)

    print("riscv-dv: %d passed, %d mismatched, %d errors, %d skipped "
          "(tests: %s, seeds %d..%d, %d instr, jobs=%d)" %
          (counts[PASS], counts[MISMATCH], counts[ERROR], counts[SKIP],
           " ".join(TESTS), SEED0, SEED0 + ITER - 1, NINSTR, JOBS))
    if counts[SKIP]:
        print("  skipped tests encountered access faults unsupported by this SARV test platform")
    if failed:
        print("failing: %s (re-run one: make riscv-dv DV_TESTS=<test> DV_SEED0=<n> DV_ITER=1 KEEP=1)" %
              " ".join(sorted(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())