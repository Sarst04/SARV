################################################################################
# SARV verification  (run from the verification/ directory; nothing needs chmod +x)
#
#   make random       random programs: RTL (Verilator) vs Spike, signature comparison   [default]
#   make arch-test    riscv-arch-test via RISCOF: RTL vs Spike, per-instruction conformance
#   make interrupt    directed, self-checking interrupt tests (no Spike needed): priorities, masking, timer,
#                     vectored mode, S/U delegation, WFI, interrupt precision, pulses
#   make build        only build the RTL simulator
#   make check-tools  verify verilator / RISC-V gcc / spike / python3 are available
#   make clean        remove <repo>/build/verification (+ __pycache__ and ':Zone.Identifier' leftovers)
#
# Options, e.g.  make random SEEDS=1000 NINSTR=500 NOCSR=1 JOBS=8
#   SEEDS=200 SEED0=1     number of random programs / first seed
#   NINSTR=300            random blocks per program
#   NOCSR=0|1             leave CSR instructions out of the random programs
#   KEEP=0|1              keep run directories of passing seeds (failing ones are always kept)
#   JOBS=<n>              parallel tests (default: number of CPUs)
#   FAST_MEM=0|1          1 = minimal memory delays (patches a copy of hw/models/SOC.v)
#   SPIKE=spike           path to Spike (build supporting the ISA below)
#   CROSS=<prefix>        toolchain prefix, auto-detected (riscv32-/riscv64-unknown-elf-, riscv-none-elf-)
#   ISA=...               -march / Spike --isa string for the random programs
#   PYTHON=python3
#   SIG_FROM_MEM=1        read the signature from soc.DataMem.memory instead of the data bus
#   VFLAGS=...            extra verilator flags, e.g. +define+TB_TRACE (print every data-bus write)
#                         or +define+TB_TRACE_REGS (print every register write at write-back)
# interrupt only:
#   IRQ_ONLY="wfi mtimer" run only the tests whose name contains one of these words
#   IRQ_ISA=rv32imc_zicsr -march of the tests;  IRQ_SIM_TICKS=8000000 watchdog per test;  KEEP=1 keep passing dirs
# arch-test only:
#   ARCH_TEST_DIR=<dir>   existing riscv-arch-test 3.x checkout (default: cloned into <build>/riscv-arch-test)
#   ARCH_TEST_TAG=3.10.0  tag cloned when ARCH_TEST_DIR does not exist
#   ARCH_SUITES="I M B C Zicond privilege"   rv32i_m suites to run ("" = everything RISCOF selects: also A, pmp32)
#   ARCH_EXCLUDE="div divu rem remu cebreak ebreak"   skipped tests: SARV has no divider, and EBREAK/C.EBREAK are not
#                         implemented as a breakpoint exception (they raise 'illegal instruction'); remove them to see that
#   ARCH_ONLY="clui add"  run only these tests (base names), e.g. to re-run failures
################################################################################
SHELL := /bin/bash

VER_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
ROOT    := $(abspath $(VER_DIR)/..)
BUILD   ?= $(VER_DIR)/build

SEEDS ?= 200
SEED0 ?= 1
NINSTR ?= 300
NOCSR ?= 0
KEEP ?= 0
FAST_MEM ?= 0
SIG_FROM_MEM ?= 0

PYTHON    ?= python3
SPIKE     ?= spike
VERILATOR ?= verilator
ISA       ?= rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb
CROSS     ?= $(shell for p in riscv32-unknown-elf- riscv64-unknown-elf- riscv-none-elf- riscv64-linux-gnu-; do \
                 command -v $${p}gcc >/dev/null 2>&1 && { echo $$p; break; }; done)

ARCH_TEST_DIR ?= $(BUILD)/riscv-arch-test
ARCH_TEST_TAG ?= 3.10.0
ARCH_SUITES   ?= I M B C Zicond privilege
ARCH_EXCLUDE  ?= div divu rem remu 

RTL_SRCS := $(shell find $(ROOT)/hw/rtl $(ROOT)/hw/models -name '*.v' 2>/dev/null | sort)
TB_SRC   := $(VER_DIR)/tb/tb_verif.v

# simulator for the random tests
ifeq ($(FAST_MEM),1)
  OBJ := $(BUILD)/obj_fast
  SOC_FAST := $(OBJ)/SOC_fast.v
  SIM_SRCS := $(filter-out %/models/SOC.v,$(RTL_SRCS)) $(SOC_FAST)
else
  OBJ := $(BUILD)/obj
  SIM_SRCS := $(RTL_SRCS)
endif
TB_BIN := $(OBJ)/tb

# simulator for riscv-arch-test: instruction ROM enlarged to 2 MiB (patched copy of SOC.v)
ARCH_OBJ    := $(BUILD)/obj_arch
ARCH_SOC    := $(ARCH_OBJ)/SOC_arch.v
ARCH_SRCS   := $(filter-out %/models/SOC.v,$(RTL_SRCS)) $(ARCH_SOC)
ARCH_TB_BIN := $(ARCH_OBJ)/tb

VDEFS := $(if $(filter 1,$(SIG_FROM_MEM)),+define+SIG_FROM_MEM,)
VWARN := -Wno-fatal -Wno-lint -Wno-style

# environment read by the Python scripts
BUILD_DIR := $(BUILD)
TB        := $(TB_BIN)
SARV_TB   := $(ARCH_TB_BIN)
export PYTHONDONTWRITEBYTECODE := 1
export CROSS ISA SPIKE BUILD_DIR TB SEEDS SEED0 NINSTR NOCSR KEEP JOBS IRQ_ONLY IRQ_ISA IRQ_SIM_TICKS
export SARV_TB ARCH_TEST_DIR ARCH_TEST_TAG ARCH_SUITES ARCH_EXCLUDE ARCH_ONLY

.DEFAULT_GOAL := random
.PHONY: random arch-test interrupt build check-tools check-tools-irq clean

check-tools:
	@ok=1; \
	command -v $(VERILATOR) >/dev/null || { echo "MISSING: verilator"; ok=0; }; \
	[ -n "$(CROSS)" ] || { echo "MISSING: RISC-V gcc (set CROSS=<prefix>)"; ok=0; }; \
	command -v $(SPIKE) >/dev/null || { echo "MISSING: spike (set SPIKE=/path/to/spike)"; ok=0; }; \
	command -v $(PYTHON) >/dev/null || { echo "MISSING: $(PYTHON)"; ok=0; }; \
	[ $$ok = 1 ] && echo "tools OK: verilator=$$($(VERILATOR) --version | cut -d' ' -f1-2)  cross=$(CROSS)  spike=$$(command -v $(SPIKE))" || exit 1

# the interrupt tests are self-checking: Spike is not needed
check-tools-irq:
	@ok=1; \
	command -v $(VERILATOR) >/dev/null || { echo "MISSING: verilator"; ok=0; }; \
	[ -n "$(CROSS)" ] || { echo "MISSING: RISC-V gcc (set CROSS=<prefix>)"; ok=0; }; \
	command -v $(PYTHON) >/dev/null || { echo "MISSING: $(PYTHON)"; ok=0; }; \
	[ $$ok = 1 ]

# simulators
$(SOC_FAST): $(ROOT)/hw/models/SOC.v
	@mkdir -p $(OBJ)
	tr -d '\r' < $< | sed -E 's/(MIN_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\11/; s/(MAX_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\10/' > $@

$(TB_BIN): $(SIM_SRCS) $(TB_SRC)
	@mkdir -p $(OBJ)
	$(VERILATOR) --binary --timing --sv --top-module tb $(VWARN) -O1 $(VDEFS) $(VFLAGS) \
		--Mdir $(OBJ) -o tb $(SIM_SRCS) $(TB_SRC)

$(ARCH_SOC): $(ROOT)/hw/models/SOC.v
	@mkdir -p $(ARCH_OBJ)
	tr -d '\r' < $< | sed -E "s/(INSTRUCTION_MEMORY_END_ADDR[[:space:]]*=[[:space:]]*INSTRUCTION_MEMORY_BASE_ADDR[[:space:]]*\+[[:space:]]*32'd)[0-9]+/\12097152/" > $@
	@grep -q 2097152 $@ || { echo "ERROR: cannot enlarge the instruction memory (INSTRUCTION_MEMORY_END_ADDR pattern not found in SOC.v)"; rm -f $@; exit 1; }
ifeq ($(FAST_MEM),1)
	sed -i -E 's/(MIN_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\11/; s/(MAX_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\10/' $@
endif

$(ARCH_TB_BIN): $(ARCH_SRCS) $(TB_SRC)
	@mkdir -p $(ARCH_OBJ)
	$(VERILATOR) --binary --timing --sv --top-module tb $(VWARN) -O1 $(VDEFS) $(VFLAGS) \
		--Mdir $(ARCH_OBJ) -o tb $(ARCH_SRCS) $(TB_SRC)

# targets
build: check-tools $(TB_BIN)

random: check-tools $(TB_BIN)
	@$(PYTHON) $(VER_DIR)/random_test/run_random.py

interrupt: check-tools-irq $(TB_BIN)
	@$(PYTHON) $(VER_DIR)/interrupt_test/run_interrupt.py

arch-test: check-tools $(ARCH_TB_BIN)
	@$(PYTHON) $(VER_DIR)/arch_test/run_arch_test.py

clean:
	rm -rf $(BUILD)
	find $(VER_DIR) \( -name '__pycache__' -o -name '*:Zone.Identifier' \) -prune -exec rm -rf {} +
