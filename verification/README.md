# SARV verification

Checks the RTL (Verilator) against **Spike** (golden model) by comparing the final register/memory
*signature* of each program. Run everything from this directory.

| Flow | Command | What it does |
|---|---|---|
| Random differential testing | `make random` | generates random RV32 programs, runs them on Spike and on the RTL, compares |
| riscv-arch-test (RISCOF) | `make arch-test` | the official ISA-conformance tests, RTL vs Spike |
| Interrupt tests | `make interrupt` | directed, self-checking programs; the testbench injects the interrupt pins (no Spike) |

```
make random                                   # 200 seeds
make random SEEDS=1000 NINSTR=500 NOCSR=1     # more / longer / without CSR instructions
make random SEED0=42 SEEDS=1 KEEP=1           # re-run one seed and keep its files
make random FAST_MEM=1                        # minimal memory delays
make arch-test                                # I, M, B, C, Zicond suites
make interrupt                                # all interrupt tests
make interrupt IRQ_ONLY="wfi mtimer"           # only tests whose name contains one of these words
make arch-test ARCH_ONLY="clui add"           # re-run single tests
make check-tools | build | clean
```
All options are listed in the header of `Makefile`.

## Requirements
- `verilator` >= 5, `python3`
- a RISC-V GCC (`riscv32-/riscv64-unknown-elf-` or `riscv-none-elf-`, auto-detected or `CROSS=`) accepting
  `-march=rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb -mabi=ilp32`
- `spike` supporting the same ISA (`SPIKE=/path/to/spike` if it is not on `PATH`)
- arch-test only: `pip install riscof` and `git` (riscv-arch-test 3.10.0 is cloned into
  `<repo>/build/verification/riscv-arch-test`, or use `ARCH_TEST_DIR=<existing 3.x checkout>`)

## Random testing
Covers RV32I, MUL (Zmmul, no DIV), Zba/Zbb/Zbs/Zbc, Zicond, compressed (auto), loads/stores with heavy aliasing, forward
branches, bounded loops, call/return, CSR ops on `mscratch`/`mtval`/`mcause`; machine mode only. The signature is end-state
only (`x2..x28`, three CSRs, a 256-byte data window). On a mismatch the differing words are printed (word N = register xN;
words 0/1/31 = mtval/mcause/mscratch). Seeds are reproducible.

To debug a mismatch, build a tracing simulator and compare against `spike --log-commits`:
`make build VFLAGS=+define+TB_TRACE_REGS BUILD=/tmp/dbg` (prints `RW x<n> <value>` per register write).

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
