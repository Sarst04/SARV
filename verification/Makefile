################################################################################
# SARV verification  (run from the verification/ directory; nothing needs chmod +x)
#
#   make random       random programs: RTL (Verilator) vs Spike, signature comparison   [default]
#   make arch-test    riscv-arch-test 3.x (ACT3) via RISCOF: RTL vs Spike, per-instruction conformance
#   make act4         riscv-arch-test 4.x (ACT4): self-checking tests, Sail is the reference model, no Spike
#   make interrupt    directed, self-checking interrupt tests (no Spike needed): priorities, masking, timer,
#                     vectored mode, S/U delegation, WFI, interrupt precision, pulses
#   make riscv-dv     riscv-dv (Python generator) programs: RTL vs Spike, GPR write traces compared; the irq*
#                     tests add random interrupts on the RTL side and compare the final registers + data memory
#   make riscv-dv-setup  create the Python 3.12 venv the riscv-dv generator needs (once)
#   make build        only build the RTL simulator
#   make check-tools  verify verilator / RISC-V gcc / spike / python3 are available
#   make clean        remove <build> (verification/build by default) and __pycache__ / ':Zone.Identifier' leftovers
#
# Options, e.g.  make random SEEDS=1000 NINSTR=500 NOCSR=1 JOBS=8
#   SEEDS=200 SEED0=1     number of random programs / first seed
#   NINSTR=300            random blocks per program
#   NOCSR=0|1             leave CSR instructions out of the random programs
#   KEEP=0|1              keep run directories of passing seeds (failing ones are always kept)
#   JOBS=<n>              parallel tests (default: number of CPUs)
#   FAST_MEM=0|1          1 = minimal memory delays (patches a copy of hw/models/SOC.v)
#   CLMUL=0|1             ENABLE_CARRY_LESS_MULTIPLIER of the simulated core (default 1). The random and arch tests
#                         use clmul*, so with 0 they mismatch: the core then just returns rs1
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
# riscv-dv only:
#   DV_TESTS="rand arithmetic"  test types: rand arithmetic loadstore branch hazard  irq irq_arith irq_loadstore
#                               irq_branch irq_hazard (interrupt tests; try DV_TESTS="irq irq_loadstore irq_hazard")
#   DV_ITER=10 DV_SEED0=1       programs per test type / first seed
#   DV_INSTR=500                instructions per program
#   DV_PYTHON=<python>          Python (<= 3.12) with pyvsc + pyboolector (default: the venv made by riscv-dv-setup)
#   DV_DIR=<dir>                existing riscv-dv checkout (default: cloned into <build>/riscv-dv)
#   DV_REF=<commit>             commit/tag checked out after cloning (default: the commit this flow was validated with)
#   DV_SPIKE_ISA=rv32imc_zicsr_zicclsm   (irq tests run Spike with --priv=msu: SARV implements S and U mode)
#   DV_IRQ_GAP=80              minimum clocks between two random interrupt pulses (irq tests)
#   DV_GEN_OPTS="..."           extra riscv-dv generator options;  GEN_TIMEOUT/DUT_TIMEOUT/SIM_TICKS watchdogs
# act4 only:
#   ACT_EXT="I Zca"       only these extensions (default: everything the UDB config of act4/ selects)
#   ACT_JOBS=<n>          parallel jobs when generating tests and when running them (default: number of CPUs)
#   ACT_CROSS=<prefix>    RISC-V GCC prefix; ACT4 needs GCC >= 15 (default: the first of riscv64-/riscv32-unknown-elf-,
#                         riscv-none-elf- whose gcc is new enough). test_config.yaml is copied into <build> with it filled in.
#   ACT_DIR=<dir>         existing riscv-arch-test 4.x checkout (default: cloned into <build>/riscv-arch-test-act4)
#   ACT_REF=<commit>      commit checked out after cloning (the one this config was written against)
#   ACT_CLMUL=1           build the core with ENABLE_CARRY_LESS_MULTIPLIER=1 (Zbc). The core default is 0, then clmul*
#                         just return rs1; if you use 0, take Zbc/Zbkc out of act4/config/sarv-rv32/sarv-rv32.yaml too
#   ACT_ROM_BYTES=8388608 instruction ROM of the act4 simulator (has to match act4/config/sarv-rv32/link.ld and sail.json)
#   ACT_WORK=<dir>        where the ELFs, logs and results.json go (default: <build>/act4)
# arch-test only:
#   ARCH_TEST_DIR=<dir>   existing riscv-arch-test 3.x checkout (default: cloned into <build>/riscv-arch-test)
#   ARCH_TEST_TAG=3.10.0  tag cloned when ARCH_TEST_DIR does not exist
#   ARCH_SUITES="I M B C Zicond privilege"   rv32i_m suites to run ("" = everything RISCOF selects: also A, pmp32)
#   ARCH_EXCLUDE="div divu rem remu"   tests that are skipped: SARV has no divider (Zmmul only)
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
CLMUL ?= 1
SIG_FROM_MEM ?= 0

PYTHON    ?= python3
SPIKE     ?= spike
VERILATOR ?= verilator
ISA       ?= rv32imc_zba_zbb_zbc_zbs_zicond_zicsr_zcb
CROSS     ?= $(shell for p in riscv32-unknown-elf- riscv64-unknown-elf- riscv-none-elf- riscv64-linux-gnu-; do \
                 command -v $${p}gcc >/dev/null 2>&1 && { echo $$p; break; }; done)

DV_VENV   ?= $(BUILD)/riscv-dv-venv
DV_PYTHON ?= $(if $(wildcard $(DV_VENV)/bin/python),$(DV_VENV)/bin/python,python3)
DV_PYTHON_BASE ?= $(shell for p in python3.12 python3.11 python3.10 python3.9 python3; do command -v $$p >/dev/null 2>&1 && { echo $$p; break; }; done)
DV_DIR    ?= $(BUILD)/riscv-dv
DV_REF    ?= f557b89ed6881a20515481a2585e9d004cd9642b
DV_TESTS  ?= rand arithmetic
DV_ITER   ?= 10
DV_SEED0  ?= 1
DV_INSTR  ?= 500
DV_GEN_OPTS ?=
DV_SPIKE_ISA ?= rv32imc_zicsr_zicclsm
DV_IRQ_GAP ?= 80
GEN_TIMEOUT ?= 300
DUT_TIMEOUT ?= 300
SIM_TICKS   ?= 50000000
DV_OBJ    := $(BUILD)/obj_riscv_dv_clmul$(CLMUL)
DV_TB     := $(DV_OBJ)/tb

ARCH_TEST_DIR ?= $(BUILD)/riscv-arch-test
ARCH_TEST_TAG ?= 3.10.0
ARCH_SUITES   ?= I M B C Zicond privilege
ARCH_EXCLUDE  ?= div divu rem remu 

RTL_SRCS := $(shell find $(ROOT)/hw/rtl $(ROOT)/hw/models -name '*.v' 2>/dev/null | sort)
TB_SRC   := $(VER_DIR)/tb/tb_verif.v

# The core's default leaves Zbc off, so every simulator is built from a copy of SOC.v that sets the parameter.
# set_clmul(value): sed expression;  check_clmul(value): fail if SOC.v no longer matches the pattern
set_clmul   = -e 's/SARV_Core Core\(/SARV_Core \#(.ENABLE_CARRY_LESS_MULTIPLIER($(1))) Core(/'
check_clmul = @grep -q 'ENABLE_CARRY_LESS_MULTIPLIER($(1))' $@ || { echo "ERROR: cannot set the core parameters in SOC.v"; rm -f $@; exit 1; }
RTL_NO_SOC  := $(filter-out %/models/SOC.v,$(RTL_SRCS))

# simulator for the random tests
ifeq ($(FAST_MEM),1)
  OBJ := $(BUILD)/obj_fast_clmul$(CLMUL)
  FAST_SED := -e 's/(MIN_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\11/' -e 's/(MAX_DELAY[[:space:]]*=[[:space:]]*)[0-9]+/\10/'
else
  OBJ := $(BUILD)/obj_clmul$(CLMUL)
  FAST_SED :=
endif
SOC_SIM  := $(OBJ)/SOC_sim.v
SIM_SRCS := $(RTL_NO_SOC) $(SOC_SIM)
TB_BIN   := $(OBJ)/tb

# simulator for riscv-arch-test: instruction ROM enlarged to 2 MiB (patched copy of SOC.v)
ARCH_OBJ    := $(BUILD)/obj_arch_clmul$(CLMUL)
ARCH_SOC    := $(ARCH_OBJ)/SOC_arch.v
ARCH_SRCS   := $(filter-out %/models/SOC.v,$(RTL_SRCS)) $(ARCH_SOC)
ARCH_TB_BIN := $(ARCH_OBJ)/tb

# simulator and settings for riscv-arch-test 4.x (ACT4): instruction ROM 8 MiB, Zbc switched on (patched copy of SOC.v)
ACT_REF       ?= 507ed843c2f345105b8cec89ed5a4838a0cc281c
ACT_DIR       ?= $(BUILD)/riscv-arch-test-act4
ACT_WORK      ?= $(BUILD)/act4
ACT_CONFIG    ?= $(VER_DIR)/act4/config/sarv-rv32/test_config.yaml
ACT_CFG_DIR   := $(patsubst %/,%,$(dir $(abspath $(ACT_CONFIG))))
ACT_GEN_CFG   := $(BUILD)/act4_test_config.yaml
ACT_EXT       ?=
ACT_JOBS      ?= $(shell nproc 2>/dev/null || echo 1)
ACT_ROM_BYTES ?= 8388608
ACT_CLMUL     ?= $(CLMUL)
ACT_CROSS     ?= $(shell for p in riscv64-unknown-elf- riscv32-unknown-elf- riscv-none-elf-; do \
                   v=$$(command -v $${p}gcc >/dev/null 2>&1 && $${p}gcc -dumpversion | cut -d. -f1); \
                   [ -n "$$v" ] && [ "$$v" -ge 15 ] && { echo $$p; break; }; done)
ACT_OBJ       := $(BUILD)/obj_act4
ACT_SOC       := $(ACT_OBJ)/SOC_act4.v
ACT_SRCS      := $(filter-out %/models/SOC.v,$(RTL_SRCS)) $(ACT_SOC)
ACT_TB_BIN    := $(ACT_OBJ)/tb
empty :=
space := $(empty) $(empty)
comma := ,

VDEFS := $(if $(filter 1,$(SIG_FROM_MEM)),+define+SIG_FROM_MEM,)
VWARN := -Wno-fatal -Wno-lint -Wno-style

# environment read by the Python scripts
BUILD_DIR := $(BUILD)
TB        := $(TB_BIN)
SARV_TB   := $(ARCH_TB_BIN)
export PYTHONDONTWRITEBYTECODE := 1
export CROSS ISA SPIKE BUILD_DIR TB SEEDS SEED0 NINSTR NOCSR KEEP JOBS IRQ_ONLY IRQ_ISA IRQ_SIM_TICKS
export DV_PYTHON DV_DIR DV_REF DV_TESTS DV_ITER DV_SEED0 DV_INSTR DV_TB DV_GEN_OPTS DV_SPIKE_ISA DV_IRQ_GAP
export GEN_TIMEOUT DUT_TIMEOUT SIM_TICKS
export SARV_TB ARCH_TEST_DIR ARCH_TEST_TAG ARCH_SUITES ARCH_EXCLUDE ARCH_ONLY
export SARV_ACT_TB := $(ACT_TB_BIN)

.DEFAULT_GOAL := random
.PHONY: random arch-test act4 act4-sim act4-elfs act4-run act4-report check-tools-act4 interrupt riscv-dv riscv-dv-setup build check-tools check-tools-irq clean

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
$(SOC_SIM): $(ROOT)/hw/models/SOC.v
	@mkdir -p $(OBJ)
	tr -d '\r' < $< | sed -E $(call set_clmul,$(CLMUL)) $(FAST_SED) > $@
	$(call check_clmul,$(CLMUL))

$(TB_BIN): $(SIM_SRCS) $(TB_SRC)
	@mkdir -p $(OBJ)
	$(VERILATOR) --binary --timing --sv --top-module tb $(VWARN) -O1 $(VDEFS) $(VFLAGS) \
		--Mdir $(OBJ) -o tb $(SIM_SRCS) $(TB_SRC)

$(ARCH_SOC): $(ROOT)/hw/models/SOC.v
	@mkdir -p $(ARCH_OBJ)
	tr -d '\r' < $< | sed -E -e "s/(INSTRUCTION_MEMORY_END_ADDR[[:space:]]*=[[:space:]]*INSTRUCTION_MEMORY_BASE_ADDR[[:space:]]*\+[[:space:]]*32'd)[0-9]+/\12097152/" $(call set_clmul,$(CLMUL)) > $@
	@grep -q 2097152 $@ || { echo "ERROR: cannot enlarge the instruction memory (INSTRUCTION_MEMORY_END_ADDR pattern not found in SOC.v)"; rm -f $@; exit 1; }
	$(call check_clmul,$(CLMUL))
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
	@$(PYTHON) $(VER_DIR)/custom_random_test/run_random.py

interrupt: check-tools-irq $(TB_BIN)
	@$(PYTHON) $(VER_DIR)/custom_interrupt_test/run_interrupt.py

arch-test: check-tools $(ARCH_TB_BIN)
	@$(PYTHON) $(VER_DIR)/act3_RISCOF/run_arch_test.py

# ---- riscv-arch-test 4.x (ACT4) ----------------------------------------------------------------------------------
$(ACT_SOC): $(ROOT)/hw/models/SOC.v
	@mkdir -p $(ACT_OBJ)
	tr -d '\r' < $< | sed -E \
	  -e "s/(INSTRUCTION_MEMORY_END_ADDR[[:space:]]*=[[:space:]]*INSTRUCTION_MEMORY_BASE_ADDR[[:space:]]*\+[[:space:]]*32'd)[0-9]+/\1$(ACT_ROM_BYTES)/" \
	  $(call set_clmul,$(ACT_CLMUL)) > $@
	@grep -q "32'd$(ACT_ROM_BYTES)" $@ || { echo "act4: could not patch the ROM size in SOC.v"; exit 1; }
	$(call check_clmul,$(ACT_CLMUL))

$(ACT_TB_BIN): $(ACT_SRCS) $(TB_SRC)
	$(VERILATOR) --binary --timing --sv --top-module tb $(VWARN) -Wno-BLKLOOPINIT -O1 $(VFLAGS) \
		--Mdir $(ACT_OBJ) -o tb $(ACT_SRCS) $(TB_SRC)

check-tools-act4:
	@command -v $(VERILATOR) >/dev/null || { echo "act4: verilator not found"; exit 1; }
	@command -v uv >/dev/null || { echo "act4: uv not found (https://docs.astral.sh/uv/)"; exit 1; }
	@command -v sail_riscv_sim >/dev/null || { echo "act4: sail_riscv_sim not found (0.17.1, see act4/README.md)"; exit 1; }
	@[ -n "$(ACT_CROSS)" ] || { echo "act4: no RISC-V GCC >= 15 found (ACT4 refuses older ones); set ACT_CROSS=<prefix>"; exit 1; }
	@v=$$($(ACT_CROSS)gcc -dumpversion | cut -d. -f1); [ "$$v" -ge 15 ] || { echo "act4: $(ACT_CROSS)gcc is version $$v, ACT4 needs >= 15"; exit 1; }

# test_config.yaml with the compiler prefix and the (relative) paths filled in; only rewritten when it changes, so
# the ACT4 build cache is not invalidated on every run
$(ACT_GEN_CFG): $(ACT_CONFIG) check-tools-act4
	@mkdir -p $(BUILD)
	@sed -E -e 's@^compiler_exe:[^#]*@compiler_exe: $(ACT_CROSS)gcc  @' \
	        -e 's@^objdump_exe:[^#]*@objdump_exe: $(ACT_CROSS)objdump  @' \
	        -e 's@^(udb_config|linker_script|dut_include_dir): *([^ #]+)@\1: $(ACT_CFG_DIR)/\2@' $< > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

act4-sim: check-tools-act4 $(ACT_TB_BIN)

act4-elfs: $(ACT_GEN_CFG)
	@if [ ! -d "$(ACT_DIR)/.git" ]; then \
	  git clone https://github.com/riscv/riscv-arch-test "$(ACT_DIR)" && git -C "$(ACT_DIR)" checkout -q $(ACT_REF); fi
	cd "$(ACT_DIR)" && uv sync
	$(MAKE) -C "$(ACT_DIR)" CONFIG_FILES="$(ACT_GEN_CFG)" WORKDIR="$(ACT_WORK)" JOBS=$(ACT_JOBS) \
	  $(if $(strip $(ACT_EXT)),EXTENSIONS="$(subst $(space),$(comma),$(strip $(ACT_EXT)))",) elfs

act4-run: $(ACT_TB_BIN)
	@$(PYTHON) $(VER_DIR)/act4/run_act4.py run --workdir "$(ACT_WORK)" --jobs $(ACT_JOBS)

act4-report:
	@$(PYTHON) $(VER_DIR)/act4/run_act4.py report --workdir "$(ACT_WORK)"

act4: act4-sim act4-elfs
	@$(MAKE) --no-print-directory act4-run
	@$(MAKE) --no-print-directory act4-report

riscv-dv-setup:
	$(DV_PYTHON_BASE) -m venv $(DV_VENV)
	$(DV_VENV)/bin/pip install -q -r $(VER_DIR)/riscv_dv/requirements.txt
	@$(DV_VENV)/bin/python -c "import vsc, pyboolector" && echo "riscv-dv venv OK: $(DV_VENV)  (python $$($(DV_VENV)/bin/python -c 'import sys; print(sys.version.split()[0])'))"

# riscv-dv simulator: register-write trace (the GPR traces are what is compared) and the data RAM read straight
# from the memory model for the final-state dump of the interrupt tests
$(DV_TB): $(SIM_SRCS) $(TB_SRC)
	@mkdir -p $(DV_OBJ)
	$(VERILATOR) --binary --timing --sv --top-module tb $(VWARN) -O1 +define+TB_TRACE_REGS +define+SIG_FROM_MEM $(VFLAGS) \
		--Mdir $(DV_OBJ) -o tb $(SIM_SRCS) $(TB_SRC)

riscv-dv: check-tools $(DV_TB)
	@$(PYTHON) $(VER_DIR)/riscv_dv/run_riscv_dv.py

clean:
	rm -rf $(BUILD)
	find $(VER_DIR) \( -name '__pycache__' -o -name '*:Zone.Identifier' \) -prune -exec rm -rf {} +
