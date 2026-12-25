# ACT4 for SARV

ACT4 is riscv-arch-test 4.x, the version that replaced RISCOF. Instead of running each test on two machines and
comparing signatures, the framework builds a test twice, runs the first build on the Sail model to learn the right
answers, and compiles those answers into the second build. That second ELF checks itself while it runs on the DUT and
prints `RVCP-SUMMARY: TEST PASSED` or `TEST FAILED` on the UART. If it fails it also prints which instruction, which
register, the wrong value and the expected value. No Spike is involved.

The old 3.x suite is still there in `../act3_RISCOF`. Run this one from `verification/` with `make act4`, the options are
in the main README.

## Tools

You need verilator, `uv`, `sail_riscv_sim` 0.17.1 (the version riscv-arch-test pins) and a RISC-V gcc 15 or newer.
ACT4 checks the gcc version itself and stops if it is too old, and so does `make check-tools-act4`.
This is what worked on Ubuntu 24.04:

```
curl -LsSf https://astral.sh/uv/install.sh | sh

mkdir -p ~/tools/sail && cd ~/tools/sail
curl -fLO https://github.com/riscv/sail-riscv/releases/download/0.17.1/sail-riscv-Linux-x86_64.tar.gz
tar xzf sail-riscv-Linux-x86_64.tar.gz            # add .../sail-riscv-Linux-x86_64/bin to PATH

mkdir -p ~/tools/riscv && cd ~/tools/riscv
curl -fLO https://github.com/riscv-collab/riscv-gnu-toolchain/releases/download/2026.12.08/riscv64-elf-ubuntu-24.04-gcc.tar.xz
tar xJf riscv64-elf-ubuntu-24.04-gcc.tar.xz       # add .../riscv/bin to PATH
```

Any `riscv64-unknown-elf-`, `riscv32-unknown-elf-` or `riscv-none-elf-` compiler works as long as it is version 15 or
newer. The Makefile picks the first one it finds that is new enough. If you have an old gcc earlier in your PATH, that is
fine, it is skipped. To force one, use `make act4 ACT_CROSS=riscv32-unknown-elf-`.

## What is in this folder

`config/sarv-rv32/` is how we describe SARV to the framework:

- `sarv-rv32.yaml` is the architecture description (UDB). It decides which tests get generated.
- `sail.json` configures the Sail model: memory map, CLINT, which CSR bits are writable and so on. It has to say the
  same thing as the yaml file.
- `link.ld` is the linker script, `rvmodel_macros.h` has the few things the framework needs from the DUT (UART output,
  how to end the test, how to raise and clear interrupts, the timer addresses).
- `test_config.yaml` ties these together for the framework. `run_cmd.txt` is the command that runs one ELF.

`run_sarv.py` runs one ELF on the RTL. `run_act4.py` runs all of them, keeps `results.json`, and prints the report.
`known_issues.yaml` lists failures that are known and parked.

## How SARV is described

The yaml declares: I, Zmmul, C (Zca and Zcb), B (Zba, Zbb, Zbs) plus Zbc and Zbkc, Zicond, Zicsr, Zicntr, Zihintpause,
machine, supervisor and user mode, and Sm 1.11.0.

Some things are left out on purpose, so ACT4 doesn't test them:

- `M`, because there is no divider (only Zmmul).
- `A`, `Zaamo`, `Zalrsc`. The core only passes atomics out on its `atomic` pins and expects a cache behind them. The SoC in
  this repo has none, so an AMO does nothing in simulation.
- `Zihpm`. The HPM counters are 12 bits wide and there are no `mhpmevent` CSRs.
- `Sstc` and `Sm` 1.12 or later. There is no `menvcfg` and no `mstatush`. The framework writes those CSRs in its boot code
  when it sees Sm 1.12, which is why the file says 1.11.0.
- `Sv32`, `Svbare`. There is no `satp` register that does anything. It exists and reads as zero, which the spec allows.
- `Zifencei`.

One more thing that is easy to miss: Zbc is a build option of the core (`ENABLE_CARRY_LESS_MULTIPLIER`, default 0, and
then `clmul` returns its first operand). `make act4` turns it on with `ACT_CLMUL=1`. If you run with 0, take Zbc and
Zbkc out of the yaml too, or those tests will fail for a good reason.

## Memory map

SARV fetches instructions only from the ROM at `0x0000_0000`, and the only memory you can write is the RAM at
`0x8000_0000`. ACT4 expects one memory. So `link.ld` puts code and read-only data in the ROM (which can be read by
loads) and `.data`, `.bss` and the stack in the RAM. The tests are compiled with `-mcmodel=medany`; `auipc` wraps around
on RV32 so the 2 GB jump from ROM to RAM links fine. We checked that with the real toolchain.

`run_sarv.py` splits the ELF by load address: everything below `0x8000_0000` becomes `sim/instruction.hex`, the rest is
preloaded into the RAM with `+dmem`. That is why no boot code has to copy the data. The ACT4 tests are far bigger than
the 512 KB ROM of the real SoC, so `make act4-sim` builds the simulator from a patched copy of `SOC.v` with an 8 MiB ROM
(`ACT_ROM_BYTES`). `link.ld` and `sail.json` have to use the same sizes, and the RAM is the real 256 KB.

## Interrupts and the timer

MEI, MSI and SEI are input pins of the core, not registers. The testbench has an injector for them at `0x3000_0000`,
and ACT4 needs to raise and clear them one at a time, so `tb_verif.v` has a set register (`+0x10`) and a clear register
(`+0x14`) next to the old ones. The CLINT in the SoC has `mtimecmp` at `0xFFF4_4000` and `mtime` at `0xFFF4_BFF8` but no
`msip`, so MSI goes through the injector as well. In `sail.json` the CLINT sits at the same address, and Sail's own
interrupt generator is put at `0x3000_0000`.

`rvmodel_macros.h` has two numbers you may need to tune if you change the core: `RVMODEL_INTERRUPT_LATENCY` (how long a
test waits for an interrupt to arrive) and `RVMODEL_TIMER_INT_SOON_DELAY` (how many `mtime` ticks ahead the timer
interrupt is set; `mtime` ticks once per clock here).

## Results

`make act4` ends with a table per suite and a total. A line in the table is `pass`, `fail`, `xfail` (a failure that is
listed in `known_issues.yaml`) or `xpass` (listed, but passes now: delete the entry). The exit code is only non-zero when
there is a `fail`, or when not every test has a result.

State when this was written: with the check that makes an access to a non-existent CSR raise illegal instruction
(`csrExists` in `CSRReadUnit.v`) 221 of 227 tests pass and the other six are in `known_issues.yaml`. Each entry says
what the cause is and what we tried. Without that check `Exceptions_S`, `Exceptions_Sm`, `Exceptions_U` and
`Sm_csr_insufficient_priv` fail as well.

To add a known issue, put a block like this in `known_issues.yaml`:

```
- test: Sm_Zicntr-
  reason: "short reason"
```

`test` is matched against the start of the ELF file name (a `*` pattern works too).

## Where files end up

By default everything is under `verification/build/act4/sarv-rv32/`: `elfs/` has the test programs, `build/` the
intermediate builds the framework needs for Sail, and `results.json` the outcome of each test. The simulator is `build/obj_act4/tb`. A failing test leaves a
`<name>.sarvrun/` folder next to its ELF with the exact `instruction.hex` and `ram.hex` it ran. To repeat a failure:

```
python3 act4/run_sarv.py build/act4/sarv-rv32/elfs/priv/Sm/Sm_xret-00.elf
```

`run_sarv.py` reads `SARV_ACT_TB` (the simulator, default `build/obj_act4/tb`), `SARV_ACT_TICKS` (watchdog in
simulation ticks, default 20000000) and `SARV_ACT_WALL` (wall clock limit in seconds, default 900). The tests that wait
for a wake up from `wfi` and never get it sit until that watchdog fires, which takes ten seconds or so each.

`run_act4.py` can be used on its own as well: `run` with `--workdir`, `--jobs`, `--timeout`, `--budget` (stop starting new
tests after that many seconds, run it again to continue), `--filter` (only ELFs whose path contains the text) and
`--rerun`, and `report` with `--workdir` and `--known`.

## When something goes wrong

If it says the compiler is too old, you have no gcc 15 or newer on the PATH. Install one as above or pass `ACT_CROSS`.

If every test fails with "DUT generated too many traps", some CSR that the framework's boot code touches doesn't exist
in the RTL any more. The boot code writes `mcounteren`, `scounteren`, `mhpmevent3` to `mhpmevent31`, and reads or writes
`satp`. All of them must exist (reading as zero is fine).

If you rebuilt the RTL and the numbers did not change, make sure the simulator was really rebuilt (`make act4-sim`).
The old results are dropped when `build/obj_act4/tb` is newer than `results.json`, but not before.

If a test ELF no longer fits, the linker stops with an assertion from `link.ld`; the ROM and the RAM sizes are
`ACT_ROM_BYTES` and the constants at the top of `link.ld`, and `sail.json` has to be changed with them.
