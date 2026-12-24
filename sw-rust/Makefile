#///////////////////////////////////////////////////////////////////////////////
# File       : Makefile
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-24
# Description:
#   Build, inspect, and build and inspect bare-metal Rust applications for the SARV core.
#
# Revisions:
#   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
#///////////////////////////////////////////////////////////////////////////////

CARGO       ?= cargo
CARGO_FLAGS ?=
PYTHON      ?= python3

# Prefer the 32-bit prefix when available; otherwise use the 64-bit prefix.
CROSS ?= $(shell \
	if command -v riscv32-unknown-elf-objcopy >/dev/null 2>&1; then \
		echo riscv32-unknown-elf-; \
	elif command -v riscv64-unknown-elf-objcopy >/dev/null 2>&1; then \
		echo riscv64-unknown-elf-; \
	else \
		echo riscv32-unknown-elf-; \
	fi)

OBJCOPY ?= $(CROSS)objcopy
OBJDUMP ?= $(CROSS)objdump
SIZE    ?= $(CROSS)size

BIN     ?= main
EXAMPLE ?=

TARGET    := riscv32i-unknown-none-elf
BUILD_DIR := target/$(TARGET)/release
SIM_DIR   := ../sim
HEX       := $(SIM_DIR)/instruction.hex
DIS       := $(SIM_DIR)/instruction.disasm

ifeq ($(EXAMPLE),)
SELECT := --bin $(BIN)
ELF    := $(BUILD_DIR)/$(BIN)
else
SELECT := --example $(EXAMPLE)
ELF    := $(BUILD_DIR)/examples/$(EXAMPLE)
endif

.DEFAULT_GOAL := all

.PHONY: help all build disasm size clean check-tools install-tools

help:
	@echo "SARV bare-metal Rust"
	@echo ""
	@echo "Usage: make [TARGET] [OPTIONS]"
	@echo ""
	@echo "Targets:"
	@echo "  help              Show this help"
	@echo "  all               Build ELF and generate ../sim/instruction.hex"
	@echo "  build             Build the selected Rust binary or example"
	@echo "  disasm            Generate ../sim/instruction.disasm"
	@echo "  size              Show ELF section sizes"
	@echo "  check-tools       Check required host and RISC-V tools"
	@echo "  install-tools     Install Ubuntu system dependencies"
	@echo "  clean             Remove Cargo build outputs and generated images"
	@echo ""
	@echo "Selection:"
	@echo "  BIN=name          Select src/bin/name.rs (default: main)"
	@echo "  EXAMPLE=name      Select examples/name.rs instead of BIN"
	@echo ""
	@echo "Configuration:"
	@echo "  CROSS=prefix      RISC-V binutils prefix"
	@echo "  CARGO_FLAGS=...   Extra arguments passed to cargo build"
	@echo "  PYTHON=command    Python 3 executable"
	@echo ""
	@echo "Examples:"
	@echo "  make"
	@echo "  make BIN=demo disasm"
	@echo "  make CROSS=riscv64-unknown-elf- EXAMPLE=timer size"

all: build
	@mkdir -p $(SIM_DIR)
	@$(OBJCOPY) -O verilog $(ELF) $(HEX)
	@echo "Built $(HEX)"

build:
	$(CARGO) build --release $(SELECT) $(CARGO_FLAGS)

disasm: build
	@mkdir -p $(SIM_DIR)
	$(OBJDUMP) -d -S $(ELF) > $(DIS)
	@echo "Built $(DIS)"

size: build
	$(SIZE) $(ELF)

check-tools:
	@echo "Checking SARV Rust development tools..."
	@failed=0; \
	for tool in rustc cargo rustup $(PYTHON) make verilator $(OBJCOPY) $(OBJDUMP) $(SIZE); do \
		if command -v "$$tool" >/dev/null 2>&1; then \
			printf "  [OK]      %s\n" "$$tool"; \
		else \
			printf "  [MISSING] %s\n" "$$tool"; \
			failed=1; \
		fi; \
	done; \
	if command -v g++ >/dev/null 2>&1; then \
		printf "  [OK]      %s\n" "g++"; \
	else \
		printf "  [MISSING] %s\n" "g++"; \
		failed=1; \
	fi; \
	if command -v rustup >/dev/null 2>&1 && rustup target list --installed 2>/dev/null | grep -qx "$(TARGET)"; then \
		printf "  [OK]      rustup target $(TARGET)\n"; \
	else \
		printf "  [MISSING] rustup target $(TARGET)\n"; \
		failed=1; \
	fi; \
	if [ $$failed -ne 0 ]; then \
		echo ""; \
		echo "Some required tools or targets are missing."; \
		echo "Run 'make install-tools' for Ubuntu system dependencies."; \
		echo "Install Rust with rustup: https://rustup.rs"; \
		exit 1; \
	fi
	@echo "All required tools and targets are available."

install-tools:
	@echo "Installing Ubuntu system dependencies..."
	sudo apt-get update
	sudo apt-get install -y build-essential make python3 verilator binutils-riscv64-unknown-elf
	@echo ""
	@if ! command -v rustc >/dev/null 2>&1 || ! command -v cargo >/dev/null 2>&1; then \
		echo "Rust is not installed."; \
		echo "Install it with:"; \
		echo "  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh"; \
		echo "Then load the environment with:"; \
		echo "  source \"$$HOME/.cargo/env\""; \
	else \
		echo "Rust and Cargo are already installed."; \
	fi
	@echo ""
	@echo "Run 'make check-tools' to verify the environment."

clean:
	$(CARGO) clean
	rm -f $(HEX) $(DIS)
