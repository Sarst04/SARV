# SARV verification

Checks the RTL (Verilator) against **Spike** (golden model) by comparing the final register/memory
*signature* of each program. Run everything from this directory.

| Flow | Command | What it does |
|---|---|---|
| Random differential testing | `make random` | generates random RV32 programs, runs them on Spike and on the RTL, compares |
| riscv-arch-test (RISCOF) | `make arch-test` | the official ISA-conformance tests, RTL vs Spike |
| Interrupt tests | `make interrupt` | directed, self-checking programs; the testbench injects the interrupt pins (no Spike) |
| riscv-dv | `make riscv-dv` | programs from the riscv-dv generator (trap handlers, directed streams), GPR write traces RTL vs Spike; `irq*` tests add random interrupts |

```
make random                                   # 200 seeds
make random SEEDS=1000 NINSTR=500 NOCSR=1     # more / longer / without CSR instructions
make random SEED0=42 SEEDS=1 KEEP=1           # re-run one seed and keep its files
make random FAST_MEM=1                        # minimal memory delays
make arch-test                                # I, M, B, C, Zicond suites
make interrupt                                # all interrupt tests
make interrupt IRQ_ONLY="wfi mtimer"           # only tests whose name contains one of these words
make arch-test ARCH_ONLY="clui add"           # re-run single tests
make riscv-dv-setup                           # once: Python 3.12 venv for the riscv-dv generator
make riscv-dv                                 # 5 test types x 10 seeds
make riscv-dv DV_TESTS="rand hazard" DV_ITER=50 DV_INSTR=1000
make riscv-dv DV_TESTS="irq irq_loadstore irq_hazard" DV_INSTR=1000   # random interrupts during random programs
make check-tools | build | clean
```
All options are listed in the header of `Makefile`.

## Requirements
- `verilator` >= 5, `python3`
- a RISC-V GCC (`riscv32-/riscv64-unknown-elf-` or `riscv-none-elf-`, auto-detected or `CROSS=`) accepting
  `-march=rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb -mabi=ilp32`
- `spike` supporting the same ISA (`SPIKE=/path/to/spike` if it is not on `PATH`)
- riscv-dv only: `git`, Python <= 3.12 (`make riscv-dv-setup` builds a venv with riscv-dv's pinned `pyvsc`/`pyboolector`,
  see `riscv_dv/requirements.txt`), and a Spike built with Ziccclsm support (any recent Spike). riscv-dv is cloned into
  `<build>/riscv-dv` (`DV_DIR=`/`DV_REF=` to use / pin your own checkout)
- arch-test only: `pip install riscof` and `git` (riscv-arch-test 3.10.0 is cloned into
  `<repo>/build/verification/riscv-arch-test`, or use `ARCH_TEST_DIR=<existing 3.x checkout>`)

## Random testing
Covers RV32I, MUL (Zmmul, no DIV), Zba/Zbb/Zbs/Zbc, Zicond, compressed (auto), loads/stores with heavy aliasing, forward
branches, bounded loops, call/return, CSR ops on `mscratch`/`mtval`/`mcause`; machine mode only. The signature is end-state
only (`x2..x28`, three CSRs, a 256-byte data window). On a mismatch the differing words are printed (word N = register xN;
words 0/1/31 = mtval/mcause/mscratch). Seeds are reproducible.

To debug a mismatch, build a tracing simulator and compare against `spike --log-commits`:
`make build VFLAGS=+define+TB_TRACE_REGS BUILD=/tmp/dbg` (prints `RW x<n> <value>` per register write).

## riscv-dv
Uses the open-source Python flow ("pygen") of [riscv-dv](https://github.com/chipsalliance/riscv-dv), so no UVM simulator is
needed. `riscv_dv/target/sarv/riscv_core_setting.py` describes SARV to the generator: RV32I + M without DIV/REM + C, machine
mode, no FENCE/EBREAK/WFI/atomics. Test types (`DV_TESTS`): `rand` (everything), `arithmetic`, `loadstore`, `branch`, `hazard`
(back-to-back dependent instructions, numeric corner cases), and the interrupt tests `irq`, `irq_arith`, `irq_loadstore`,
`irq_branch`, `irq_hazard` (below). These programs add what the other flows do not: riscv-dv's machine-mode init and
trap-handler code, `mepc`/`mcause`/`mtvec` handling, and directed instruction streams.

How the two sides are made comparable:
- one ELF per program (`riscv_dv/link.ld`): code at 0x0, data at 0x80000000. Spike runs it with exactly these two memories
  (`-m0x0:..,0x80000000:.. --no-dm --disable-dtb --pc=0`, no boot ROM), so PCs, `jal` link values and `auipc`/`la` results are
  identical on both sides;
- the RTL has no boot copy loop: the testbench loads the initial data image (`+dmem=`) right after reset (the data RAM clears
  itself while `rst` is high) and ends the run on the write to `tohost` (`+tohost=`);
- **what is compared**: every committed GPR write, in order. Spike gives them with `--log-commits`, the RTL with the
  `TB_TRACE_REGS` register-write monitor (`make riscv-dv` builds its own simulator `build/obj_riscv_dv/tb` with it), so the
  first diverging instruction is reported (Spike pc + opcode, `riscv_dv/trace_utils.py`). Nothing is normalised or masked;
- Spike gets `zicclsm`: SARV executes misaligned loads/stores in hardware instead of trapping, and riscv-dv's directed
  load/store streams generate them.

### Interrupt tests (`irq*`)
Asynchronous interrupts cannot be replayed on Spike, but they must be *architecturally invisible*: a program that does not
care about interrupts has to end in the same state whether or not interrupts were taken in between. So the same random
programs are generated with `--enable_interrupt=1` (`mstatus.MIE/SIE`, `mie` set, so riscv-dv's own interrupt handler, which
saves all GPRs, reads `mstatus/mie/mip` and `mret`s, runs on every interrupt), the testbench raises random interrupt pulses on
MEI/MSI/SEI (`+irq_rand=<seed>`, no program support needed) and Spike gets none. Then compared:
the last value of every GPR and the data pages of riscv-dv (`begin_signature..end_signature` of `link.ld`, dumped from the
RTL data memory, and rebuilt from the data image plus Spike's committed stores). The number of interrupts actually taken is
reported per program. Random CSR instructions are off in these tests (they could read `mepc/mcause/mip` at a different time
and rightfully disagree), and Spike runs with `--priv=msu` because the generator also sets `SIE/SPIE`.
This checks interrupt entry/return at arbitrary points of the instruction stream (branches, loads/stores, multi-cycle
multiplies, compressed instructions). Not covered: timer interrupts (the SARV CLINT is not at Spike's address; see
`make interrupt` for `mtimecmp`), WFI, vectored mode, nesting and delegation (all in `make interrupt`).
`DV_IRQ_GAP` (default 80) sets the minimum number of clocks between two pulses.

Known limits (riscv-dv pygen / SARV, not hidden): riscv-dv's B-extension is the pre-ratification draft, so Zba/Zbb/Zbc/Zbs,
Zicond and Zcb are covered by `make random` / `make arch-test` only; pygen's sub-program (call-stack) generator and several
directed streams are broken upstream, so `--num_of_sub_program=0` and only the streams listed in `run_riscv_dv.py` are used.
Some generated programs are invalid and are reported as `skipped`, not as failures: pygen sometimes uses `x0` or an unset
register as a load/store base, so Spike takes an access fault that SARV, having no access-fault exception, does not
(a few % of the `loadstore`/`hazard` seeds); for the interrupt tests also programs whose `jal` stream picks riscv-dv's reserved
kernel-stack register as link register (the handler would save the GPRs to a wild address).
Requirements: Spike with Ziccclsm support (`zicclsm` in `--isa`); with Verilator 5.020 `VFLAGS=-Wno-BLKLOOPINIT`
(a pre-existing error in `DataMemory.v`, not touched here); riscv-dv is pinned to the commit in `DV_REF` and needs
Python <= 3.12 (`make riscv-dv-setup` builds a venv). To look at a failing run again:
`python3 riscv_dv/trace_diff.py build/riscv-dv-run/<test_seed>` (failing run directories are always kept).

**mstatus.FS/VS/XS/SD**: SARV has no floating-point, vector or other extension state, and riscv-dv writes random `FS`/`VS` values
into `mstatus` during its init. These fields are now read-only zero in the RTL (they used to be plain read/write bits, so a
`csrr mstatus` returned values Spike could not produce); this is allowed for an implementation without F/V.

## riscv-arch-test
Runs rv32i_m **I, M, B (Zba/Zbb/Zbc/Zbs), C (Zca/Zcb), Zicond**. The ISA string in `arch_test/sarv_isa.yaml` decides which
tests RISCOF selects; `div/divu/rem/remu` are excluded (SARV has only Zmmul) and so is `cebreak` (EBREAK/C.EBREAK raise
*illegal instruction* instead of *breakpoint*; remove it from `ARCH_EXCLUDE` to see that).

How the DUT side works: code is linked at 0x0 (ROM) and `.data` in RAM at 0x80000000; `RVMODEL_BOOT` copies the initial data
image ROM -> RAM, `RVMODEL_HALT` writes the sim-end address, and the testbench dumps `[begin_signature, end_signature)`
(`+sig_begin/+sig_end`). Several tests are far bigger than SARV's 70000-byte ROM (jal-01 is ~1.7 MB), so the arch-test
simulator is built from a patched *copy* of `SOC.v` with a 2 MiB instruction memory;

## Interrupt tests
`make interrupt` assembles every `interrupt_test/tests/*.S`, runs it on the RTL and reads its verdict from the
signature window (`PASS`, or `FAIL` + the id, expected and actual value of the failing check; the runner prints the
source line). Spike is not involved: interrupt timing is not comparable between an ISS and an RTL, so each test checks
the architected behaviour itself (mcause/mepc/mstatus, ordering, masking, timing bounds, checksums).
Needs only `verilator` and a RISC-V gcc accepting `-march=rv32imc_zicsr`.

Stimulus: `tb/tb_verif.v` has an *interrupt injector*: a store to `0x3000_0000` drives the MEI/MSI/SEI pins now,
`0x3000_0004/8/C` (value / width / delay) schedule a level or a pulse N clocks later. MTI comes from the CLINT
(`mtimecmp`), SSIP from `csrs mip`. `+define+TB_TRACE_IRQ` prints every pin change. See `interrupt_test/irq.h`.

| Test | What it checks |
|---|---|
| t01 mei_basic | one MEI: mcause, mepc, mstatus (MPP/MPIE/MIE) on entry and after `mret`, once only |
| t02 priority | MEI, MSI, MTI, SEI, SSI pending together are taken in that order |
| t03 masking | `mie` / `mstatus.MIE` gating, not taken before the enabling write, level re-trigger |
| t04 mtimer | CLINT timer interrupt: never early, bounded latency, mtimecmp acknowledge |
| t05 vectored | `mtvec` vectored mode: `BASE+4*cause` for interrupts, `BASE` for exceptions |
| t06 privilege | `mideleg`, S-mode traps (scause/sepc/sstatus), M interrupts always on below M, U-mode, SSIP via `sip` |
| t07 wfi | WFI sleeps; a source disabled in `mie` does not wake it |
| t08 precision | 128 runs of a mixed kernel with one MEI injected at a different clock each: checksum and mepc must be exact |
| t09 mip_write | writing the read-only pending bits of `mip` must not raise an interrupt |
| t10 wfi_epc | after WFI the interrupt is taken on the next instruction (`mepc = pc + 4`) |
| t11 wfi_mie0 | WFI wakes for an `mie`-enabled pending interrupt even with `mstatus.MIE = 0` |
| t12 pulse | short MEI pulses: any trap taken must carry an interrupt cause (never 0) |
| t13 wfi_edge | WFI with the interrupt already pending, back-to-back WFIs, WFI after a trap |

Handlers in t01-t08 wait for `mip` to drop before `mret` (the pin to `mip` path has latency), so those tests are not
sensitive to that race; t09/t12 are the ones that probe it on purpose.
