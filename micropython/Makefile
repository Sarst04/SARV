# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Build and test firmware.
# Project       : MicroPython on SARV
# =============================================================================
#   make fetch              Clone pinned MicroPython into build/micropython
#   make                    Build firmware -> ../sim/instruction.hex
#   make firmware           Build firmware
#   make sim                Build RTL simulator (hw/)
#   make run                Start the REPL in the simulator
#   make run SCRIPT=x.py    Run a Python script in the simulator
#   make test               Run tests/ in parallel
#   make clean              Remove firmware build
#   make distclean          Also remove upstream MicroPython checkout
#
# Options: ROM_KB, RAM_KB, STACK_KB, CPU_HZ, OPT, WERROR,
#          CROSS_COMPILE, MPY_DIR, JOBS
################################################################################

SELF_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
ROOT     := $(abspath $(SELF_DIR)/..)

MPY_VERSION ?= v1.26.1
MPY_DIR     ?= $(SELF_DIR)build/micropython

PYTHON      ?= python3
JOBS        ?= $(shell nproc 2>/dev/null || echo 2)
SCRIPT      ?=

SIM_BIN     := $(ROOT)/hw/build/hw/obj_dir/tb
HEX         := $(ROOT)/sim/instruction.hex

.DEFAULT_GOAL := all
.PHONY: all firmware disasm size sim run test fetch clean distclean help

all: firmware

firmware disasm size:
	@$(MAKE) --no-print-directory -f firmware.mk \
		MPY_DIR='$(MPY_DIR)' \
		$(if $(filter firmware,$@),all,$@)

sim:
	@$(MAKE) --no-print-directory -C $(ROOT)/hw build

run: firmware sim
	@$(PYTHON) scripts/sarv_run.py \
		--sim "$(SIM_BIN)" \
		--hex "$(HEX)" \
		$(if $(SCRIPT),"$(SCRIPT)",)

test: sim
	@$(PYTHON) scripts/run_tests.py \
		--sim "$(SIM_BIN)" \
		--hex "$(HEX)" \
		-j "$(JOBS)"

fetch:
	@if [ -f "$(MPY_DIR)/py/mkenv.mk" ]; then \
		echo "MicroPython already available in $(MPY_DIR)"; \
	elif [ -e "$(MPY_DIR)" ]; then \
		echo "Error: $(MPY_DIR) exists but is not a valid MicroPython checkout."; \
		exit 1; \
	else \
		mkdir -p "$(dir $(MPY_DIR))"; \
		git clone --depth 1 --branch "$(MPY_VERSION)" \
			https://github.com/micropython/micropython "$(MPY_DIR)"; \
	fi

clean:
	@rm -rf "$(SELF_DIR)build/fw"
	@rm -f "$(HEX)"

distclean: clean
	@rm -rf "$(SELF_DIR)build/micropython"

help:
	@sed -n '2,/^####/p' $(lastword $(MAKEFILE_LIST)) | \
		sed 's/^# \{0,1\}//; /^###/d'
