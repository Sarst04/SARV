# MicroPython on SARV

A MicroPython port for the SARV core and its simulated SoC. It boots to a REPL in the Verilator
simulation, can run scripts, and gives Python access to the SoC registers.

Based on MicroPython **v1.26.1**. About 240 KB of code, 17 KB static RAM, about 215 KB left for the Python heap.

## Quick start

Ubuntu 24.04 (on Windows use WSL):

```sh
sudo apt install git make g++ python3 verilator \
     gcc-riscv64-unknown-elf picolibc-riscv64-unknown-elf

cd sw/micropython
make fetch        # clone MicroPython into build/micropython (skip if you have it, see MPY_DIR)
make              # build the firmware -> <repo>/sim/instruction.hex
make sim          # build the RTL simulator
make run          # start the REPL, Ctrl-D exits
```

```
MicroPython v1.26.1 on 2026-12-16; SARV-SoC with SARV RV32I
>>> 2**100
1267650600228229401496703205376
>>> import time, machine
>>> time.ticks_us(), machine.freq()
(1243, 847457627)
```

## Commands

| Command | What it does |
| :--- | :--- |
| `make fetch` | clone the pinned MicroPython version into `build/micropython` |
| `make` | build the firmware and write `sim/instruction.hex` |
| `make sim` | build the simulator (`hw/`) |
| `make run` | interactive REPL |
| `make run SCRIPT=file.py` | run a script, print its output |
| `make test` | run all tests in `tests/`, in parallel |
| `make size` / `make disasm` | section sizes / disassembly of the firmware |
| `make clean` / `make distclean` | remove the firmware build / also `build/micropython` |

Options (command line): `CPU_HZ`, `ROM_KB`, `RAM_KB`, `STACK_KB`, `OPT` (default `-Os`),
`WERROR=1`, `CROSS_COMPILE=<prefix>`, `MPY_DIR=<path>`, `JOBS=<n>`.
The build starts clean by itself when headers or options change.

MicroPython is searched in `MPY_DIR`, else `../micropython` next to the SARV repo, else
`build/micropython`.

## Running code

```sh
make run                                  # REPL
make run SCRIPT=examples.py               # script
python3 scripts/sarv_run.py -c "print(6*7)"
python3 scripts/sarv_run.py --timeout 60 script.py
```

`sarv_run.py` returns 0 on success, 1 if the script raised an exception (the traceback goes to
stderr), 2 for simulator problems and 3 on timeout. A script may end the simulation with
`machine.reset()`.

In the REPL, Ctrl-E starts paste mode (finish with Ctrl-D), which is the safe way to paste code.
Ctrl-D at an empty prompt ends the simulation.

## What is included

`sys`, `gc`, `micropython`, `array`, `collections` (deque, OrderedDict, namedtuple), `struct`,
`math`, `cmath`, `json`, `re`, `binascii`, `hashlib`, `heapq`, `random`, `errno`, `io`, `os`,
`platform`, `select`, `deflate`, `framebuf`, `uctypes`, `time`, `machine`, f-strings, big integers,
single-precision floats, `help()`.

Not available: a filesystem (`import` of `.py` files and `open()` fail), Ctrl-C to stop a running
program (the UART has no receive interrupt), `asyncio`, threads, native/viper code.

### Hardware access

```python
import machine, time, uctypes

machine.mem32[0x80000000] = 0x1234           # any address: RAM, CLINT, UART
machine.mem8 / machine.mem16 / machine.mem32
machine.freq()                               # clock in Hz (CPU_HZ)
machine.idle()                               # the pause instruction (Zihintpause)
machine.reset()                              # ends the simulation

time.ticks_ms(), time.ticks_us(), time.ticks_cpu()   # CLINT mtime, one tick per clock
time.sleep_ms(5)                                     # busy wait on mtime

buf = bytearray(8)
s = uctypes.struct(uctypes.addressof(buf), {"a": uctypes.UINT32 | 0}, uctypes.LITTLE_ENDIAN)
```

- `machine.mem32[...]` returns a **negative** number when bit 31 is set (upstream MicroPython
  behaviour on 32-bit ports). Use `machine.mem32[addr] & 0xFFFFFFFF`.
- Time is simulated time. The simulator runs about 1.5 ms of target time per second of real
  time, so `time.sleep_ms(1000)` takes several minutes of waiting.

## Memory map

From `hw/models/SOC.v`, kept in `include/sarv_soc.h`:

| Range | Use |
| :--- | :--- |
| `0x00000000` + 512 KB | instruction memory: code, read-only data, image of `.data` |
| `0x80000000` + 256 KB | data memory: `.data`, `.bss`, stack (16 KB), then the GC heap |
| `0x10000000` | UART: `+0` data (write: print, read: receive), `+4` status (bit 0: receive ready) |
| `0x20000000` | any write ends the simulation |
| `0xfff4bff8` | CLINT `mtime` (64 bit, one tick per clock) |

If you change the memory sizes in `SOC.v`, pass the same to the build:
`make ROM_KB=1024 RAM_KB=512`.

## Directory structure

```
sw/micropython/
  Makefile         commands for users
  firmware.mk      the MicroPython build (toolchain detection, flags, link)
  include/
    sarv_soc.h       memory map and register access
    mpconfigport.h   MicroPython features
    mphalport.h      HAL declarations
    sarv_machine.h   port part of the machine module
    qstrdefsport.h
  src/
    main.c           startup, REPL loop, garbage collector hook
    mphalport.c      console (UART) and time (CLINT)
    stubs.c          no-filesystem stubs, fatal errors, C library glue
    trap.c           trap report
    startup.S        reset entry, trap vector
  linker/sarv.ld     memory layout, sizes come from the Makefile
  scripts/
    sarv_run.py      REPL and script runner
    run_tests.py     parallel test runner
    check_isa.py     post-link check for instructions the core lacks
  tests/test_*.py    tests, run inside the simulator
hw/models/UART/uart.v  simulation UART (stdin/stdout), not part of this directory
```

## Requirements on the core and the testbench

- **Return address prediction.** The core must check a predicted return target against the real
  target in the execute stage. Without that, a wrong prediction can be accepted when two returns
  follow each other, and the code after the call site runs twice: `time.ticks_diff(10, 0)` then
  returns garbage. `test_hardware.py` contains a regression check for this.
- **UART.** `hw/models/UART/uart.v` with the registers listed above (receive is fetched from stdin
  when the status register is read).
- **Simulation length.** `hw/tb/tb.v` stops after 900 ms of target time (`#900_000_000`); a longer
  program ends early and `sarv_run.py` reports that the simulator ended before the program finished.

## Toolchain

`riscv32-unknown-elf-`, `riscv64-unknown-elf-` and `riscv-none-elf-` compilers are found
automatically (`CROSS_COMPILE` overrides). Both picolibc and newlib work: picolibc is used when the
toolchain has it.

The firmware is compiled for `rv32i_zmmul_zicsr_zca_zcb_zba_zbb_zbs`, but libc, libm and libgcc
come from the plain `rv32i/ilp32` multilib. SARV has no divider and no FPU, so a library built
for `rv32im` or `rv32gc` would contain `div` or float instructions that fault when executed.
After every link `scripts/check_isa.py` disassembles the firmware and fails the build if it finds
such an instruction.

## Tests

`make test` runs every `tests/test_*.py` in its own simulator, in parallel (about 2 minutes).
A test prints `PASS <name>` or `FAIL <name>`; it passes when there is no `FAIL`, at least one
`PASS` and no exception.

| File | Covers |
| :--- | :--- |
| `test_core.py` | calls, exceptions, generators, classes, GC, stack limit, memory errors |
| `test_numeric.py` | software division, shifts, big integers, floats, `math` |
| `test_modules.py` | `json`, `re`, `struct`, `array`, `collections`, `binascii`, `heapq`, `random` |
| `test_hardware.py` | `time` against the CLINT, `machine.mem*`, `uctypes`, `idle` |

Run one file: `python3 scripts/run_tests.py tests/test_core.py`. Add `-v` to see passing output.

## Troubleshooting

| Message | Cause |
| :--- | :--- |
| `MicroPython not found` | run `make fetch` or set `MPY_DIR` |
| `No RISC-V GCC found` | install a toolchain or set `CROSS_COMPILE` |
| `ISA check ... instructions SARV does not implement` | the libraries are not plain rv32i/ilp32, use another toolchain |
| `simulator not found` / `firmware not found` | run `make sim` / `make` |
| `TRAP: illegal instruction` at run time | the core executed an instruction it does not implement |
