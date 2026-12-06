# SARV verification

Random differential testing: for each seed a random RV32 program is generated, run on **Spike**
(golden model) and on the RTL (Verilator), and the final register/memory *signature* is compared.
A mismatch is a bug candidate. Run everything from this directory.

```
make                      # = make random
make random SEEDS=1000 NINSTR=500
make random NOCSR=1       # no CSR instructions
make random SEED0=42 SEEDS=1 KEEP=1     # re-run a single seed and keep its files
make random FAST_MEM=1    # minimal memory delays
make check-tools | build | clean
```
All options are listed in the header of `Makefile`.

## Requirements
`verilator` >= 5, a RISC-V GCC (`riscv32-/riscv64-unknown-elf-` or `riscv-none-elf-`, auto-detected or `CROSS=`)
that accepts `-march=rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb`, a `spike` built for the same ISA (`SPIKE=/path/to/spike`),
and `python3`.

## Layout
```
verification/
├── Makefile              build + run; all options documented at the top
├── README.md
├── scripts/
│   ├── gen_random.py     random program generator
│   └── run_random.sh     per-seed flow: generate, assemble, Spike, RTL, compare
├── ld/
│   ├── dut.ld            RTL link script   (code @0x0)
│   └── spike.ld          Spike link script (code @0x80010000)
└── tb/
    └── tb_verif.v        testbench: UART, sim-end, signature dump, watchdog
```

## Coverage
Covered: RV32I, MUL (no DIV), Zba/Zbb/Zbs/Zbc, Zicond, compressed (auto), loads/stores with heavy aliasing,
forward branches, bounded loops, call/return, CSR ops on `mscratch`/`mtval`/`mcause`, machine mode only.

Not covered: S/U modes, traps/interrupts, misaligned accesses, other CSRs, performance counters, CLINT.
The signature is end-state only (registers `x2..x28`, three CSRs, and a 256-byte data window).
