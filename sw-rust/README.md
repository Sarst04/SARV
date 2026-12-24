# Rust on SARV

A bare-metal Rust runtime and hardware abstraction layer for the **SARV** RISC-V
core. Applications are `no_std`/`no_main` programs that execute directly on
SARV.

The crate has no external Rust dependencies. The default `alloc` feature
provides a heap allocator for `Vec`, `String`, `Box`, and `format!`.

## Features

- Reset/startup code: initializes `.data` and `.bss`, sets the stack and trap vector.
- Trap handling: machine-mode interrupts, exceptions, and user-defined handlers.
- CSR access: machine trap registers and 64-bit cycle/retired-instruction counters.
- Interrupt utilities: source masking, global enable/disable, critical sections, and `Mutex`.
- CLINT: `mtime`, `mtimecmp`, and cycle-based delays.
- UART: byte/line input and `print!` / `println!`.
- SARV execution throttling through `mcpirate` and `mcpictrl`.
- Optional heap allocator with aligned allocation and free-block coalescing.

## Requirements

- Ubuntu or another Linux environment supported by the SARV build flow.
- Rust toolchain installed through [rustup](https://rustup.rs), including the
  `riscv32i-unknown-none-elf` target selected by `rust-toolchain.toml`.
- GNU Make, Python 3, a C/C++ build toolchain, and Verilator 5.
- RISC-V binutils providing `objcopy`, `objdump`, and `size`.

The Makefile detects either the `riscv32-unknown-elf-` or
`riscv64-unknown-elf-` binutils prefix. Override it with `CROSS` if necessary.

Check the environment and install Ubuntu system dependencies:

```sh
make -C sw-rust help
make -C sw-rust check-tools
make -C sw-rust install-tools
```

`install-tools` installs system packages with `apt`; Rust itself is managed
separately by rustup. After installing Rust, restart the shell or run:

```sh
source "$HOME/.cargo/env"
```

## Build and run on SARV

The Rust Makefile builds the selected application and converts its ELF file into
`sim/instruction.hex`. Execution is handled by the SARV hardware/simulation
Makefile in `hw/`; the Rust package does not provide a separate `run` target.

Run the following commands from the SARV repository root:

```sh
# Build the default Rust application and generate sim/instruction.hex
make -C sw-rust

# Run the generated program on the SARV simulation
make -C hw
```

To run an example, select it when building, then invoke the same hardware
simulation target:

```sh
# Build the self-test example
make -C sw-rust EXAMPLE=selftest

# Run it on SARV
make -C hw
```

Other examples:

```sh
make -C sw-rust EXAMPLE=timer
make -C hw

make -C sw-rust EXAMPLE=baremetal
make -C hw

make -C sw-rust EXAMPLE=echo
make -C hw
```

**Important:** `make -C hw` runs the image currently present in
`sim/instruction.hex`. Build the desired Rust or C application first; otherwise
the simulation may execute an older image. The Rust and C software flows share
this simulation image, so building either one replaces it.

Use release builds for simulation. The release profile enables optimization and
LTO to reduce code size and improve performance.

## Build, inspect, and clean

Run these commands from the SARV repository root:

```sh
# Build the default binary and generate instruction.hex
make -C sw-rust

# Build a named binary under src/bin/
make -C sw-rust BIN=demo

# Build an example
make -C sw-rust EXAMPLE=selftest

# Generate a disassembly listing
make -C sw-rust EXAMPLE=selftest disasm

# Show ELF section sizes
make -C sw-rust EXAMPLE=selftest size

# Remove Cargo build outputs and generated simulation images
make -C sw-rust clean
```

The equivalent Cargo build command, when run inside `sw-rust/`, is:

```sh
cargo build --release
cargo build --release --example selftest
```

Cargo builds the ELF but does not generate `sim/instruction.hex`; use the
Makefile target to perform the ELF-to-HEX conversion.

## Available examples

| Example | Purpose |
| --- | --- |
| `baremetal` | Arithmetic, bitwise, memory, hash, and matrix workloads with cycle counts |
| `echo` | Reads a UART line and echoes it; enter `quit` to exit |
| `selftest` | Checks startup, arithmetic, heap allocation, exceptions, timer interrupts, and throttling |
| `timer` | Demonstrates the machine-timer interrupt |

## Write an application

Edit `src/bin/main.rs`, or add another binary under `src/bin/` and select it
with `make -C sw-rust BIN=name`. Example programs can be placed under
`examples/` and selected with `make -C sw-rust EXAMPLE=name`.

A minimal application:

```rust
#![no_std]
#![no_main]

use sarv::println;

sarv::entry!(main);

fn main() -> ! {
    println!("Hello from Rust on SARV!");
    sarv::exit()
}
```

For heap-backed types, enable the default `alloc` feature and import the
allocation types/macros:

```rust
extern crate alloc;

use alloc::vec::Vec;
use sarv::println;

let values: Vec<u32> = (1..=5).map(|x| x * x).collect();
println!("{values:?}");
```

## Runtime modules

| Module / macro | Description |
| --- | --- |
| `sarv::uart` | UART byte and line I/O |
| `print!`, `println!` | Formatted UART output |
| `sarv::clint` | Machine timer and cycle delays |
| `sarv::csr` | Machine CSRs and performance counters |
| `sarv::interrupt` | Interrupt masking, critical sections, and `Mutex` |
| `sarv::interrupt!` | Declare a machine interrupt handler |
| `sarv::exception!` | Declare an exception handler |
| `sarv::throttle` | SARV execution-throttling controls |
| `sarv::heap` | Global allocator, when `alloc` is enabled |
| `sarv::entry!` | Declare the application entry point |
| `sarv::exit` | Stop the simulation |

## Target and memory configuration

The configured target is `riscv32i-unknown-none-elf`. The project enables the
following code-generation features:

- `Zmmul`, `Zca`, `Zcb`
- `Zba`, `Zbb`, `Zbs`, `Zicond`
- `Zicsr`

The target deliberately does not enable `M` or `A`: SARV implements `Zmmul`
rather than hardware divide/remainder, and the current simulation memory models
do not implement the atomic memory operations required by the `A` extension.
Integer division and remainder are therefore provided by compiler runtime
software routines. No floating-point extension is enabled.

The linker script, `sarv.ld`, defines this default memory layout:

| Region | Base address | Size |
| --- | ---: | ---: |
| ROM | `0x00000000` | 32 KiB |
| RAM | `0x80000000` | 32 KiB |
| Stack | Top of RAM | 4 KiB |

The heap occupies the available RAM between `.bss` and the reserved stack when
the `alloc` feature is enabled. The simulation models may support larger
memories, but the linker script intentionally uses the same 32 KiB ROM/RAM
sizes as the C software environment.

## Important limitations

- **Single hart:** the runtime's critical sections and `Mutex` are designed for
  the current single-hart execution environment.
- **No atomic extension:** do not use Rust atomic operations that require
  hardware atomics; use the interrupt critical-section API for shared state.
- **No hardware divide/remainder:** `Zmmul` supplies multiplication only.
- **Machine mode:** applications execute in machine mode.
- **Interrupts start disabled:** applications must explicitly unmask sources
  and enable global interrupts.
- **No stack-overflow guard:** stack exhaustion can corrupt adjacent RAM.
- **Simulation exit:** `sarv::exit()` writes the simulation-end register and
  then loops. On hardware without that register, it does not provide a
  platform-specific shutdown mechanism.

## Use from another crate

Add the local runtime as a dependency:

```toml
[dependencies]
sarv = { path = "../SARV/sw-rust" }
```

Use the SARV target configuration and linker setup for the application crate.
The `build.rs` in this crate demonstrates how to pass `sarv.ld` to the linker.
If the application lives outside this directory, make sure the linker-script
path is valid for that project layout.
