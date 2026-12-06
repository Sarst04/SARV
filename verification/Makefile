################################################################################
# File       : Makefile
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Description:
# SARV verification: random programs, RTL (Verilator) vs Spike (golden model)
# Run from the verification/ directory.
#
#   make              same as 'make random'
#   make random       generate SEEDS random programs, run on Spike and RTL, compare
#   make build        only build the RTL simulator
#   make check-tools  verify verilator / RISC-V gcc / spike / python3 are available
#   make clean        remove <repo>/build/verification
#
# Options (e.g.  make random SEEDS=1000 NINSTR=500 NOCSR=1):
#   SEEDS=200 SEED0=1     number of programs / first seed
#   NINSTR=300            random blocks per program
#   NOCSR=0|1             leave CSR instructions out
#   KEEP=0|1              keep run directories of passing seeds (failing ones are always kept)
#   FAST_MEM=0|1          1 = minimal memory delays (patches a copy of hw/models/SOC.v)
#   SPIKE=spike           path to Spike
#   CROSS=<prefix>        toolchain prefix, auto-detected (riscv32-/riscv64-unknown-elf-, riscv-none-elf-)
#   ISA=...               -march / Spike --isa string
#   SIG_FROM_MEM=1        read the signature from soc.DataMem.memory instead of the data bus
#   VFLAGS=...            extra verilator flags, e.g. +define+TB_TRACE (print every data-bus write)
#                         or +define+TB_TRACE_REGS (print every register write at write-back)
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

SPIKE     ?= spike
VERILATOR ?= verilator
ISA       ?= rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb
CROSS     ?= $(shell for p in riscv32-unknown-elf- riscv64-unknown-elf- riscv-none-elf- riscv64-linux-gnu-; do \
                 command -v $${p}gcc >/dev/null 2>&1 && { echo $$p; break; }; done)

RTL_SRCS := $(shell find $(ROOT)/hw/rtl $(ROOT)/hw/models -name '*.v' 2>/dev/null | sort)
TB_SRC   := $(VER_DIR)/tb/tb_verif.v

ifeq ($(FAST_MEM),1)
  OBJ := $(BUILD)/obj_fast
  SOC_FAST := $(OBJ)/SOC_fast.v
  SIM_SRCS := $(filter-out %/models/SOC.v,$(RTL_SRCS)) $(SOC_FAST)
else
  OBJ := $(BUILD)/obj
  SIM_SRCS := $(RTL_SRCS)
endif

BUILD_DIR := $(BUILD)
TB := $(OBJ)/tb
export CROSS ISA SPIKE VER_DIR BUILD_DIR TB SEEDS SEED0 NINSTR NOCSR KEEP

VDEFS := $(if $(filter 1,$(SIG_FROM_MEM)),+define+SIG_FROM_MEM,)
VWARN := -Wno-fatal -Wno-lint -Wno-style

.DEFAULT_GOAL := random
.PHONY: random build check-tools clean

check-tools:
	@ok=1; \
	command -v $(VERILATOR) >/dev/null || { echo "MISSING: verilator"; ok=0; }; \
	[ -n "$(CROSS)" ] || { echo "MISSING: RISC-V gcc (set CROSS=<prefix>)"; ok=0; }; \
	command -v $(SPIKE) >/dev/null || { echo "MISSING: spike (set SPIKE=/path/to/spike)"; ok=0; }; \
	command -v python3 >/dev/null || { echo "MISSING: python3"; ok=0; }; \
	[ $$ok = 1 ] && echo "tools OK: verilator=$$($(VERILATOR) --version | cut -d' ' -f1-2)  cross=$(CROSS)  spike=$$(command -v $(SPIKE))" || exit 1

$(SOC_FAST): $(ROOT)/hw/models/SOC.v
	@mkdir -p $(OBJ)
	tr -d '\r' < $< | sed -E 's/(MIN_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\11/; s/(MAX_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\10/' > $@

$(TB): $(SIM_SRCS) $(TB_SRC)
	@mkdir -p $(OBJ)
	$(VERILATOR) --binary --timing --sv --top-module tb $(VWARN) -O1 $(VDEFS) $(VFLAGS) \
		--Mdir $(OBJ) -o tb $(SIM_SRCS) $(TB_SRC)

build: check-tools $(TB)

random: check-tools $(TB)
	@$(VER_DIR)/scripts/run_random.sh

clean:
	rm -rf $(BUILD)
