# SARV formal verification

## What is formal verification?

Simulation runs a design with the inputs you chose. Formal verification asks a
solver to search **every** possible input for a sequence that breaks a rule.

- A rule is an assertion, such as "`add` writes `rs1 + rs2` to `rd`".
- Unknown inputs (instructions, data, wait states, interrupts) are left free.
- A **FAIL** comes with a counterexample: a waveform that breaks the rule.
- A **PASS** here means no counterexample exists within a fixed number of cycles
  from reset. This is *bounded model checking*, not a proof for all time.

## SARV formal

`SARV_Core` is checked with
[riscv-formal](https://github.com/YosysHQ/riscv-formal). It compares what the
core reports for each retired instruction with a model of the RISC-V ISA.
Nothing under `hw/` is modified.

## Formal architecture

![SARV formal architecture](docs/architecture.svg)

**RVFI** (RISC-V Formal Interface) is the trace port. Each time an instruction
retires, it reports what that instruction did. The checks only look at this
port and at the buses.

**Build flow.** `prepare.py` clones riscv-formal at a pinned commit, joins a
copy of the RTL into `build/`, adds the trace logic and runs `genchecks.py`,
which writes one job per check. `run.py` runs the jobs in parallel.

**Checks**

| From | Checks |
|---|---|
| riscv-formal | instruction models, `reg`, `pc_fwd`, `pc_bwd`, `causal`, `unique`, `liveness`, `cover`, `ill`, `imem`, `dmem`, `csrw`, `csr_ill`, `csrc_*` |
| Added for SARV | 13 Zicond and Zcb instruction models, `sarv_warl`, `sarv_intr`, `sarv_instret`, `sarv_pc_fwd_stable` |

**Files**

| File | Purpose |
|---|---|
| `wrapper.sv` | memories, interrupts, per-check assumptions |
| `checks.cfg` | depths, CSRs and defines |
| `rvfi/` | trace logic |
| `rtl/mul_altops.v` | multiplier substitute |
| `gen_insns.py` | Zicond and Zcb models |
| `props/` | SARV checks |
| `prepare.py`, `run.py`, `show_trace.py` | build, run, read counterexamples |
| `docs/` | architecture schematic |
| `repro/` | bug reproductions in simulation |

`prepare.py` also patches one riscv-formal check, `csrc_inc`, which failed on
correct behaviour.

## Running it

**Needs:** Python 3, git, [Yosys](https://github.com/YosysHQ/yosys),
[SBY](https://github.com/YosysHQ/sby) and Bitwuzla. The
[OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) includes the
last three. `make repro` also needs Icarus Verilog.

```sh
cd formal
make check                        # all jobs
make check CHECK="insn_ csr_ill"  # jobs whose names start with these words
make check JOBS=8 TIMEOUT=3600
make repro                        # run the bug reproductions in simulation
make clean
```

**Reading results**

```sh
cat build/report.md               # verdict of every job
python3 show_trace.py pc_fwd_ch0  # instructions leading to a failure
```

A full run took about 75 minutes on 2 cores.

**Tool versions used:** Yosys 0.33, SBY `yosys-0.33`, Bitwuzla 0.11.1-dev. This
old Yosys passes `--smt2 -i`, which current Bitwuzla rejects, so a wrapper
script that drops the two flags was needed. The OSS CAD Suite was not tried.

## What is assumed

A PASS only holds under these assumptions.

| Assumption | Checks | Why |
|---|---|---|
| SYSTEM instructions with `funct3 = 0` have `rd = x0` | all | SARV runs these reserved encodings instead of trapping |
| Multiplies return the riscv-formal `ALTOPS` values | all | real multipliers are too hard for the solver |
| No CSR access that traps, or to `0xFFF` | `csrc_*` | these checks would count them as writes |
| No user-counter access below M-mode | `csrw` | SARV has no `mcounteren`, so these trap |
| `mcountinhibit` is not written | `csrc_inc`, `csrc_upcnt` | counters must run |
| No `wfi`, `mcpictrl` access or `PAUSE`-like `fence` | `liveness` | these stall by design |
| Memory waits at most 2 cycles, and an acknowledged data request stays acknowledged while held | `liveness` | as in `hw/models/Memory`; without it the core can stall forever |
| Misaligned stores do not partly overlap the checked word | `dmem` | the checker tracks one address |
| Code does not change | `sarv_pc_fwd_stable` | rules out failures caused by overwritten code |

## Not verified

- **Unbounded behaviour:** depths are about 12 to 26 cycles (`checks.cfg`).
- **Multiplier arithmetic:** replaced by `rtl/mul_altops.v`.
- **`clmul`, `clmulh`, `clmulr`:** the solver did not finish in 900 s.
- **Atomics:** riscv-formal has no models for them.
- **Privilege behaviour:** trap entry, `mret`/`sret`, delegation, S-mode CSRs
  and interrupt priority. Only a few CSR permissions, the WARL bits and `mepc`
  on interrupts are checked.
- **Outside `SARV_Core`:** caches, SoC and peripherals.
