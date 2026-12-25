# SARV A Risc-V
<p align="center">
  <img src="docs/assets/logo-gif.gif" alt="SARV32 Core Logo" width="900">
</p>

**SARV** is a 32-bit RISC-V processor based on the RV32I ISA. It currently supports the **rv32i_sstc_zaamo_zalrsc_zba_zbb_zbc_zbs_zca_zcb_zicntr_zicond_zicsr_zihintpause_zihpm_zmmul** ISA, together with **machine**, **supervisor**, and **user** privilege modes.

The core is written in Verilog HDL and targets FPGA and ASIC implementations. It is designed as a compact embedded processor with a modular RTL architecture.

---

## Documentation

- [Architectural & ABI Comparisons](docs/architectural_comparisons.md#architectural-comparisons)
- [CSR & interrupts](docs/csr_interrupts.md#csr-interrupts)
- [Critical Path](docs/critical_path.md#critical-path)
- [Power Control](docs/clock_throttling.md#clock-throttling)
- [Branch Prediction](docs/branch_prediction.md#branch-prediction)
- [Return Address Stack](docs/return_address_stack.md#return-address-stack)
- [Verification of SARV](verification/README.md)
- [ MicroPython on SARV](micropython/README.md)
- [SARV formal verification](formal/README.md)
- [ Rust on SARV](sw-rust/README.md)

## ISA Support

| Extension | Description | Status |
| :--- | :--- | :--- |
| **RV32I** | Base Integer Instructions | Full |
| **Zmmul** | Integer Multiplication (no division) | Full |
| **Zicond** | Conditional Operations | Full |
| **Zihintpause** | Pause Hint Instruction | Full |

### Compressed Instructions (C)

| Sub-extension | Description | Status |
| :--- | :--- | :--- |
| Zca | Integer Compressed Instructions | Full |
| Zcb | Additional Compressed Instructions | Full |

### Atomic Instructions (A)

| Sub-extension | Description | Status |
| :--- | :--- | :--- |
| Zalrcs | Load-Reserved/Store-Conditional Instructions | Full |
| Zammo | Atomic Memory Operations | Full |

*Atomic instructions are passed through the pipeline and handled by the data cach*

### Bit Manipulation (B)

| Sub-extension | Description | Status |
| :--- | :--- | :--- |
| Zba | Address Generation | Full |
| Zbb | Basic Bit-Manipulation | Full |
| Zbs | Single-Bit Operations | Full |
| Zbc | Carry-less Multiplication | Full |

### Control & Status

| Extension | Description | Status |
| :--- | :--- | :--- |
| **Zicsr** | Control Status Registers | Full |
| **Zicntr** | Base Counters and Timers | Full |
| **Zihpm** | Hardware Performance Monitors | Only mhpmcounter3-9 |

## Privilege Modes

SARV currently implements the three standard RISC-V privilege modes:

| Mode | Description | Status |
| :--- | :--- | :--- |
| **M-mode** | Machine mode | Supported |
| **S-mode** | Supervisor mode | Supported |
| **U-mode** | User mode | Supported |

Supervisor trap and interrupt handling is supported through the corresponding supervisor CSRs and delegation mechanisms.

### Interrupts

### Machine Interrupts

| Interrupt | Description | Status |
| :--- | :--- | :--- |
| MEI | Machine External Interrupt | Supported |
| MTI | Machine Timer Interrupt | Supported |
| MSI | Machine Software Interrupt | Supported |

### Supervisor Interrupts

| Interrupt | Description | Status |
| :--- | :--- | :--- |
| SEI | Supervisor External Interrupt | Supported |
| STI | Supervisor Timer Interrupt | Supported |
| SSI | Supervisor Software Interrupt | Supported |

- Supervisor interrupt delegation is handled through `mideleg`.
- SARV includes support for the **Supervisor-level Timer Compare extension (Sstc)**.

### Power Management

| Feature | Description | Status |
| :--- | :--- | :--- |
| **WFI** | Wait for Interrupt — halts core until IRQ | Supported |
| Clock throttling | Runtime control of switching activity | Supported |

---

## CoreMark Performance

| Metric | Value |
| :--- | :--- |
| CoreMark | 2555.353466 |
| Frequency | 850 MHz (simulated) |
| CoreMark/MHz | 3.01 |
| Simulation | Gate-level, ideal memory |
| Flags      | -march=rv32ib_zicond_zmmul_zicsr_zca -mabi=ilp32 -Ofast |

*Measured in gate-level simulation without cache/memory latency. Provides architectural comparison point.*

*The design under test uses:*

- A Branch Target Buffer (BTB) with 8 entries (`BRANCH_PREDICTION_ENTRY_INDEX_BITS = 3`).
- A Return Address Stack (RAS) with 2 entries (`RETURN_ADDRESS_PREDICTION_ENTRY_INDEX_BITS = 1`).
- `ENABLE_CARRY_LESS_MULTIPLIER = 0`.
- `ENABLE_EMBEDDED_BASE = 0`.

## Verification

| Test Suite | Status |
| :--- | :--- |
| CoreMark | Pass |
| unprivilege Custom tests | Pass |
| M/S/U privilege Custom tests | Pass |
| riscv-arch-test (RISCOF) | Pass|
| Random differential testing | Pass |
| riscv-dv (RTL vs Spike, incl. random interrupts) | Pass |
| formal verification(riscv-formal) | Pass|
| ACT4 | Pass|


## Synthesis Results

### Technology: Nangate 45nm Open Cell Library

| Metric | Value |
| :--- | :--- |
| **Total Area** | 46,642.302000 µm² |
| **Cell Count** | 35,240 |
| **KGE** | 58.4 kGE |
| **Sequential Area** | 16,406.4 µm² (35.18%) |
| **Synthesis Tool** | Yosys |
| **Post-synthesis estimated Fmax** | 850 MHz |

- A Branch Target Buffer (BTB) with 8 entries (`BRANCH_PREDICTION_ENTRY_INDEX_BITS = 3`).
- A Return Address Stack (RAS) with 2 entries (`RETURN_ADDRESS_PREDICTION_ENTRY_INDEX_BITS = 1`).
- `ENABLE_CARRY_LESS_MULTIPLIER = 0`.
- `ENABLE_EMBEDDED_BASE = 0`.


<p align="left">
  <img src="docs/assets/asicFinal.webp"
       alt="SARV ASIC Layout"
       width="500">
</p>

*ASIC layout of the SARV core.*


## Architecture

The figure below shows the top level organization of the SARV core. Detailed down to wire and module documentation are available in the `docs/` directory:
[complete schematic](docs/Schematic/schematic.pdf)

<p align="center">
  <img src="docs/assets/schematicBigPicture.svg"
       alt="SARV Architecture"
       width="900">
</p>

## Simulation

The SARV core has been tested using:

- **Simulator:** Verilator

### Compile & Run Hardware

```sh
make -C hw
```

### Compile Software

```sh
make -C sw 
```


## License

SARV is licensed under the **CERN Open Hardware Licence Version 2 – Strongly Reciprocal (CERN-OHL-S-2.0)**.

You are free to use, modify, and manufacture hardware based on this project,
provided you comply with the terms of the CERN-OHL-S v2.

See the [LICENSE](LICENSE) file for details.