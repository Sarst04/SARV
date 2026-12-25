# SARV verification

This folder is everything we use to check the RTL. There are five separate flows. They all simulate the same
design with Verilator (`hw/rtl` plus `hw/models/SOC.v`, driven by the testbench in `tb/`), but each one asks
a different question, so none of them replaces the others.

| make target | what it asks | needs |
|---|---|---|
| `make random` | does the core end up in the same state as Spike after a random program? | Spike |
| `make arch-test` | does it pass the official riscv-arch-test 3.x suite (ACT3, through RISCOF)? | Spike, RISCOF |
| `make act4` | does it pass the new riscv-arch-test 4.x suite (ACT4, self-checking tests)? | Sail, GCC 15+, uv |
| `make interrupt` | does it handle interrupts the way the privileged spec says? | nothing extra |
| `make riscv-dv` | does it write the same registers as Spike, instruction by instruction, on riscv-dv programs? | Spike, riscv-dv |

Run everything from this directory. Build output goes to `verification/build/` (git-ignored) and `make clean`
removes it.

A good first command is

```
make check-tools
```

It tells you what is missing for the Spike based flows (verilator, a RISC-V gcc, spike, python3). Plain `make`
runs `make random`.

## What is in each folder

`tb/` has `tb_verif.v`, the one testbench every flow uses. It prints whatever the program sends to the UART
(`0x1000_0000`), stops when the program writes to `0x2000_0000`, and can dump a signature window to a file. It also has
a small interrupt injector at `0x3000_0000`, so a program can raise the MEI, MSI and SEI pins itself: a write to `+0x0`
sets the pins right now, `+0x4`, `+0x8` and `+0xC` schedule a level or a pulse some clocks later, and `+0x10` and
`+0x14` set or clear single pins without touching the others (ACT4 needs that). The plusargs are `+timeout`, `+sig`,
`+sig_begin`, `+sig_end`, `+tohost`, `+dmem`, `+irq_rand`, `+irq_pins`, `+irq_gap` and `+irq_len`; the top of the file
explains each of them.

`lib.py` has the few helpers the runners share: the number of CPUs, turning an ELF into ROM or RAM hex files, looking
up an ELF symbol, and fixing the terminal if a child process leaves it in a bad state.

`custom_random_test/` is our own random differential test. `gen_random.py` writes a random RV32 program from a seed,
`run_random.py` runs it on Spike and on the RTL and compares the result, and `dut.ld` and `spike.ld` are the two
linker scripts.

`act3_RISCOF/` is the old riscv-arch-test (3.10) run through RISCOF. It has the RISCOF config (`config.ini`,
`sarv_isa.yaml`, `sarv_platform.yaml`), the SARV plugin in `sarv/` (how to build and run the DUT, plus the header and
linker script in `env/`), a Spike plugin in `spike/`, and `run_arch_test.py` which drives all of it.

`act4/` is the new riscv-arch-test (4.x). It has the description of the core for the framework
(`config/sarv-rv32/`), `run_sarv.py` to run one test ELF on the RTL, `run_act4.py` to run all of them and print the
report, and `known_issues.yaml` for failures we know about and have parked. It has its own README with the details.

`custom_interrupt_test/` has thirteen directed interrupt tests written in assembly (`tests/t01` to `t13`), the header
they share (`irq.h`) and `run_interrupt.py`. The tests check themselves, so no reference model is involved.

`riscv_dv/` connects the riscv-dv random program generator. `run_riscv_dv.py` generates, runs and compares,
`trace_utils.py` and `trace_diff.py` compare the register-write traces and show the first difference, `target/sarv/`
tells the generator what SARV supports, and `link.ld` is the linker script for these programs.

## Requirements

For everything you need `verilator` 5 or newer and `python3`.

The flows that use Spike (`random`, `arch-test`, `riscv-dv`) also need a RISC-V gcc and a Spike that understands the
same ISA. The compiler is looked for as `riscv32-unknown-elf-`, `riscv64-unknown-elf-`, `riscv-none-elf-` or
`riscv64-linux-gnu-`, in that order, or you pass `CROSS=<prefix>`. It has to accept
`-march=rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb -mabi=ilp32`. If Spike is not on your PATH, use `SPIKE=/path/to/spike`.

`arch-test` also needs `pip install riscof` and `git`, because the suite is cloned into `build/riscv-arch-test`.

`act4` needs `uv`, `sail_riscv_sim` 0.17.1 and a RISC-V gcc **15 or newer**. The gcc that comes with Ubuntu is too
old, ACT4 refuses it. The Makefile looks for a new enough one on its own, see below.

`riscv-dv` needs `git` and Python 3.12 or older. Run `make riscv-dv-setup` once, it builds a virtualenv with the exact
`pyvsc` and `pyboolector` that riscv-dv wants (`riscv_dv/requirements.txt`). Spike must support `zicclsm`.

`interrupt` only needs verilator and a RISC-V gcc that accepts `-march=rv32imc_zicsr`.

## Options that work for every flow

| option | default | meaning |
|---|---|---|
| `BUILD=<dir>` | `verification/build` | where simulators, clones and results go |
| `JOBS=<n>` | number of CPUs | how many tests run in parallel |
| `CROSS=<prefix>` | auto | toolchain prefix for the Spike based flows and `interrupt` |
| `SPIKE=<path>` | `spike` | Spike executable |
| `VERILATOR=<path>` | `verilator` | Verilator executable |
| `PYTHON=<python>` | `python3` | Python used by the runners |
| `VFLAGS="..."` | empty | extra Verilator flags, see the note below |
| `KEEP=1` | 0 | keep the run directory of passing tests too (failing ones are always kept) |

`make build` only builds the simulator, `make check-tools` checks the tools, `make clean` deletes `build/`.

`VFLAGS` is mostly useful with three debug defines in the testbench: `+define+TB_TRACE` prints every committed
data-bus write, `+define+TB_TRACE_REGS` prints every register write, and `+define+TB_TRACE_IRQ` prints every change
of the interrupt pins. With Verilator 5.020 you may also need `VFLAGS=-Wno-BLKLOOPINIT`.

## make random

This is the quickest flow and the first one to run after an RTL change. `gen_random.py` makes a random RV32 program
from a seed: RV32I, multiply (no divide), Zba, Zbb, Zbc, Zbs, Zicond, compressed instructions, loads and stores that
alias a lot, forward branches, bounded loops, calls and returns, and CSR instructions on `mscratch`, `mtval` and
`mcause`. Machine mode only. The same ELF runs on Spike and on the RTL, and the program ends by storing a 128 word
signature: registers `x2` to `x28`, the three CSRs and the data area the program worked on. Both signatures are
compared. When they differ you get the differing words (word N is register xN, words 0, 1 and 31 are `mtval`, `mcause`
and `mscratch`). Seeds are reproducible.

```
make random                                   # 200 seeds
make random SEEDS=1000 NINSTR=500 NOCSR=1     # more programs, longer, no CSR instructions
make random SEED0=42 SEEDS=1 KEEP=1           # run one seed again and keep its files
make random FAST_MEM=1                        # minimal memory wait states
```

| option | default | meaning |
|---|---|---|
| `SEEDS` | 200 | number of programs |
| `SEED0` | 1 | first seed |
| `NINSTR` | 300 | random blocks per program |
| `NOCSR` | 0 | 1 leaves the CSR instructions out |
| `FAST_MEM` | 0 | 1 makes the memory answer without random delays (uses a patched copy of `SOC.v`) |
| `ISA` | `rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb` | used for `-march` and for Spike `--isa` |
| `SIG_FROM_MEM` | 0 | 1 reads the signature from the data memory model instead of the data bus |
| `DUT_TIMEOUT`, `SIM_TICKS` | 300 s, 50000000 | wall clock and simulation watchdogs |

When a seed fails and you want to see where, build a simulator with register tracing
(`make build VFLAGS=+define+TB_TRACE_REGS BUILD=/tmp/dbg`), run the program, and compare its `RW x<n> <value>` lines
with `spike --log-commits`.

## make arch-test (ACT3, RISCOF)

This is riscv-arch-test 3.10.0 through RISCOF. RISCOF builds every test twice, once for the RTL and once for Spike,
and compares the memory signature. By default it runs the I, M, B, C, Zicond and privilege suites and skips `div`,
`divu`, `rem` and `remu`, because SARV only has Zmmul. Which tests RISCOF picks depends on the ISA string in
`act3_RISCOF/sarv_isa.yaml`.

On the DUT side the program is linked at 0x0 (ROM) with `.data` in the RAM at `0x8000_0000`, the boot code copies the
initial data from ROM to RAM, and at the end the testbench dumps the signature window (`+sig_begin` and `+sig_end` are
taken from the ELF symbols). Some tests are much bigger than the 512 KB ROM of the real SoC (`jal-01` is around
1.7 MB), so this flow builds its simulator from a patched copy of `SOC.v` with a 2 MiB ROM.

```
make arch-test
make arch-test ARCH_ONLY="clui add"           # only these tests, handy to re-run failures
make arch-test ARCH_SUITES="I M"              # only some suites
make arch-test ARCH_TEST_DIR=/path/to/riscv-arch-test   # use your own 3.x checkout
```

| option | default | meaning |
|---|---|---|
| `ARCH_SUITES` | `I M B C Zicond privilege` | suites to run. Empty means everything RISCOF selects (that adds A and pmp32) |
| `ARCH_EXCLUDE` | `div divu rem remu` | tests to skip |
| `ARCH_ONLY` | empty | run only these tests (base names) |
| `ARCH_TEST_DIR` | `build/riscv-arch-test` | existing checkout. If it does not exist the suite is cloned there |
| `ARCH_TEST_TAG` | `3.10.0` | tag to clone |

## make act4 (ACT4)

ACT4 is the new generation of riscv-arch-test. The tests check themselves: the Sail model works out the expected
results when a test is built and they are compiled into the ELF, so there is nothing to compare afterwards and no
Spike. A test prints `RVCP-SUMMARY: TEST PASSED` or `TEST FAILED` plus the instruction, the register, and the wrong and
the expected value. We describe SARV to the framework in `act4/config/sarv-rv32/`, so ACT4 only generates tests for what
SARV really claims to implement.

```
make act4                       # build the simulator, generate the tests, run them, print the report
make act4 ACT_EXT="I Zca"       # only some extensions
make act4-sim                   # just the simulator
make act4-elfs                  # just generate the test ELFs
make act4-run                   # just run them
make act4-report                # just print the report again
```

Generating the tests takes a while the first time (about 900 builds), the run itself a few minutes. Both steps carry
on where they stopped if you interrupt them. Results are kept in `<ACT_WORK>/sarv-rv32/results.json`, and they are
thrown away automatically when the simulator is newer than that file, so after an RTL change a plain `make act4`
simulates everything again.

The report counts `pass`, `fail`, `xfail` and `xpass`. An xfail is a failure listed in `act4/known_issues.yaml` (with
the reason), an xpass is a listed test that passes now, so its entry can go. `make act4` only returns an error when a
test fails that is not listed.

| option | default | meaning |
|---|---|---|
| `ACT_EXT` | empty (all) | extensions to generate, for example `"I Zca"` |
| `ACT_JOBS` | number of CPUs | parallel jobs for generating and running |
| `ACT_CROSS` | auto | gcc prefix: the first of `riscv64-unknown-elf-`, `riscv32-unknown-elf-`, `riscv-none-elf-` whose gcc is version 15 or newer. A copy of `test_config.yaml` with the prefix filled in is written to `build/`, so you never have to edit the file in `act4/` |
| `ACT_DIR` | `build/riscv-arch-test-act4` | existing riscv-arch-test 4.x checkout, otherwise it is cloned there |
| `ACT_REF` | pinned commit | commit checked out after cloning |
| `ACT_CLMUL` | 1 | builds the core with `ENABLE_CARRY_LESS_MULTIPLIER=1` (Zbc). The core default is 0, and then `clmul` just returns rs1. If you use 0, also take Zbc and Zbkc out of `sarv-rv32.yaml` |
| `ACT_ROM_BYTES` | 8388608 | ROM size of the act4 simulator. It has to match `link.ld` and `sail.json` |
| `ACT_WORK` | `build/act4` | where the ELFs, logs and `results.json` go |

To run a single test by hand: `python3 act4/run_sarv.py <file.elf>`. It uses `SARV_ACT_TB` for the simulator,
`SARV_ACT_TICKS` for the simulation watchdog and `SARV_ACT_WALL` for a wall clock limit. More in `act4/README.md`.

State today: with the check that makes an access to a non-existent CSR raise illegal instruction (`csrExists` in
`CSRReadUnit.v`), 221 of the 227 tests pass and the other 6 are in `known_issues.yaml` with their causes. Without that
check `Exceptions_S`, `Exceptions_Sm`, `Exceptions_U` and `Sm_csr_insufficient_priv` fail too.

## make interrupt

Thirteen assembly programs in `custom_interrupt_test/tests/`. The runner assembles each one, runs it on the RTL and
reads the verdict the program wrote into the signature window: `PASS`, or `FAIL` with the id of the failing check and
the expected and actual value (the runner also prints the source line). Spike is not used. Interrupt timing can't be
compared between an instruction set simulator and an RTL, so each test checks the architecture itself: `mcause`,
`mepc`, `mstatus`, ordering, masking, timing bounds, checksums.

The stimulus comes from the injector in `tb/tb_verif.v`. MTI comes from the CLINT through `mtimecmp` and SSIP comes
from `csrs mip`. `custom_interrupt_test/irq.h` has the macros the tests use.

```
make interrupt
make interrupt IRQ_ONLY="wfi mtimer"          # only tests whose name contains one of these words
```

| option | default | meaning |
|---|---|---|
| `IRQ_ONLY` | all | run only tests whose name contains one of these words |
| `IRQ_ISA` | `rv32imc_zicsr` | `-march` of the tests |
| `IRQ_SIM_TICKS` | 8000000 | watchdog per test, in simulation ticks |

| test | what it checks |
|---|---|
| t01 mei_basic | one MEI: `mcause`, `mepc`, `mstatus` (MPP, MPIE, MIE) on entry and after `mret`, taken once |
| t02 priority | MEI, MSI, MTI, SEI and SSI pending together come in that order |
| t03 masking | `mie` and `mstatus.MIE` gating, nothing before the enabling write, level re-trigger |
| t04 mtimer | CLINT timer interrupt: never early, bounded latency, acknowledged through `mtimecmp` |
| t05 vectored | vectored `mtvec`: `BASE+4*cause` for interrupts, `BASE` for exceptions |
| t06 privilege | `mideleg`, S-mode traps (`scause`, `sepc`, `sstatus`), M interrupts always on below M, U-mode, SSIP through `sip` |
| t07 wfi | WFI sleeps, and a source that is disabled in `mie` does not wake it |
| t08 precision | 128 runs of a mixed kernel with one MEI at a different clock each time: checksum and `mepc` must be exact |
| t09 mip_write | writing the read-only pending bits of `mip` must not raise an interrupt |
| t10 wfi_epc | after WFI the interrupt is taken on the next instruction (`mepc = pc + 4`) |
| t11 wfi_mie0 | WFI wakes for an enabled pending interrupt even when `mstatus.MIE` is 0 |
| t12 pulse | MEI pulses of 1 to 32 clocks, the handler drops the pin and returns at once without waiting for `mip` |
| t13 wfi_edge | WFI corner cases: interrupt already pending, two WFIs in a row, WFI right after a trap |

If you change interrupt behaviour, keep t13 in mind: it does `csrsi mstatus, 8` followed by `wfi` with an interrupt
already pending, and it expects the trap *after* the `wfi`. A design that takes the interrupt right after the
`mstatus` write fails it (the `wfi` then sleeps with nothing left to wake it).

## make riscv-dv

This uses the Python flow of [riscv-dv](https://github.com/chipsalliance/riscv-dv) (pygen), so no UVM simulator is
needed. `riscv_dv/target/sarv/riscv_core_setting.py` tells the generator what SARV has: RV32I, M without divide, C,
machine mode, no FENCE, EBREAK, WFI or atomics. Compared with the other flows it adds riscv-dv's own machine mode
setup and trap handler code, `mepc`, `mcause` and `mtvec` handling, and its directed instruction streams.

Run `make riscv-dv-setup` once, then:

```
make riscv-dv                                              # rand and arithmetic, 10 seeds each
make riscv-dv DV_TESTS="rand hazard" DV_ITER=50 DV_INSTR=1000
make riscv-dv DV_TESTS="irq irq_loadstore irq_hazard" DV_INSTR=1000
```

| option | default | meaning |
|---|---|---|
| `DV_TESTS` | `rand arithmetic` | test types: `rand arithmetic loadstore branch hazard`, and the interrupt types `irq irq_arith irq_loadstore irq_branch irq_hazard` |
| `DV_ITER` | 10 | programs per test type |
| `DV_SEED0` | 1 | first seed |
| `DV_INSTR` | 500 | instructions per program |
| `DV_IRQ_GAP` | 80 | minimum clocks between two random interrupt pulses (irq tests) |
| `DV_SPIKE_ISA` | `rv32imc_zicsr_zicclsm` | Spike `--isa` (the irq tests run Spike with `--priv=msu`) |
| `DV_PYTHON` | the venv from `riscv-dv-setup` | Python (3.12 or older) with pyvsc and pyboolector |
| `DV_DIR` | `build/riscv-dv` | existing riscv-dv checkout, otherwise it is cloned there |
| `DV_REF` | pinned commit | commit checked out after cloning |
| `DV_GEN_OPTS` | empty | extra generator options |
| `GEN_TIMEOUT`, `DUT_TIMEOUT`, `SIM_TICKS` | 300 s, 300 s, 50000000 | watchdogs |

To make the two sides comparable, each program is one ELF (`riscv_dv/link.ld`, code at 0x0, data at `0x8000_0000`).
Spike runs it with exactly those two memories and no boot ROM, so PCs, `jal` link values and `auipc` results match.
The RTL has no boot copy loop: the testbench loads the initial data image with `+dmem` right after reset and ends the
run on the write to `tohost`. What gets compared is every committed GPR write, in order: Spike gives them with
`--log-commits`, the RTL with the `TB_TRACE_REGS` monitor (this flow builds its own simulator with it). So a failure
names the first instruction that went wrong. Nothing is masked. Spike gets `zicclsm` because SARV does misaligned
loads and stores in hardware and riscv-dv generates them.

The `irq*` tests work differently. An interrupt can't be replayed on Spike, but it should be invisible: a program that
doesn't care about interrupts must end in the same state whether or not some were taken on the way. So the same kind
of random program is generated with interrupts enabled, the testbench raises random pulses on MEI, MSI and SEI
(`+irq_rand`), Spike gets none, and only the final registers and the data pages are compared. The number of interrupts
that were actually taken is printed for each program. Random CSR instructions are off in these tests, because they
could read `mepc` or `mip` at a different time and would rightfully disagree. Timer interrupts, WFI, vectored mode,
nesting and delegation are not covered here, those are in `make interrupt`.

Some limits to know about. riscv-dv's B extension is the old draft one, so Zba, Zbb, Zbc, Zbs, Zicond and Zcb are only
covered by `make random` and `make arch-test`. Several pygen features are broken upstream, so sub-programs are off.
A few generated programs are invalid (pygen sometimes uses `x0` or an unset register as a load/store base, Spike takes
an access fault and SARV has none), and they show up as `skipped`, not as failures. To look at a failing run again use
`python3 riscv_dv/trace_diff.py build/riscv-dv-run/<test_seed>`; failing run directories are always kept.

## Which one to run

After a small RTL change, `make interrupt` and `make random` are usually enough to catch a mistake, and both are
quick. Before you commit something that touches the CSR unit, the decoder or the pipeline control, add `make act4` and
`make arch-test`. `make riscv-dv` is slower but it is the one that finds problems around traps and odd instruction
sequences, so run it with a few hundred seeds once in a while.
