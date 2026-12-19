################################################################################
# File       : Makefile
# Author     : Sayyid Amirreza Sayyid Torabi
# Description: Verilator build / lint / run targets for SARV.
#
# Usage:
#   make                  Build and run
#   make build            Build simulation
#   make run              Run simulation
#   make lint             Lint RTL and testbench
#   make clean            Remove generated files
################################################################################

VERILATOR ?= verilator
+SEED     ?= 1
THREADS   ?= 1
TRACE 	  ?= 0

ifeq ($(TRACE),1)
TRACE_FLAGS := --trace --trace-depth 0 -DTRACE
endif

HW_DIR   := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
ROOT_DIR := $(abspath $(HW_DIR)/..)

TOP      := tb
BUILD_DIR := $(HW_DIR)/build/hw
OBJ_DIR  := $(BUILD_DIR)/obj_dir
BIN      := $(OBJ_DIR)/$(TOP)

RTL_CORE  := $(HW_DIR)/rtl/SARV
MODELS    := $(HW_DIR)/models
TB_DIR    := $(HW_DIR)/tb



SV_SOURCES := \
	$(RTL_CORE)/utility/Register.v \
	$(RTL_CORE)/utility/RegisterFile.v \
	$(RTL_CORE)/utility/CircularBuffer.v \
	$(RTL_CORE)/utility/adder32.v \
	$(RTL_CORE)/utility/adder64.v \
	$(RTL_CORE)/utility/comparator.v \
	\
	$(RTL_CORE)/AddressGeneration/AddressGenerationStage.v \
	$(RTL_CORE)/AddressGeneration/BranchPredictionUnit.v \
	$(RTL_CORE)/AddressGeneration/JumpUnit.v \
	\
	$(RTL_CORE)/CSRUnit/CSRCPIManager.v \
	$(RTL_CORE)/CSRUnit/CSRController.v \
	$(RTL_CORE)/CSRUnit/CSRCounter.v \
	$(RTL_CORE)/CSRUnit/CSRDualCounter.v \
	$(RTL_CORE)/CSRUnit/CSRDualInRegister.v \
	$(RTL_CORE)/CSRUnit/CSRInterInterruptController.v \
	$(RTL_CORE)/CSRUnit/CSRReadUnit.v \
	$(RTL_CORE)/CSRUnit/CSRSleepingUnit.v \
	$(RTL_CORE)/CSRUnit/CSRTrapHandler.v \
	$(RTL_CORE)/CSRUnit/CSRTrapsPCGenerator.v \
	$(RTL_CORE)/CSRUnit/CSRTripleInRegister.v \
	$(RTL_CORE)/CSRUnit/CSRUnit.v \
	$(RTL_CORE)/CSRUnit/CSRWriteUnit.v \
	$(RTL_CORE)/CSRUnit/CSRsstc.v \
	\
	$(RTL_CORE)/Decode/ControlUnit.v \
	$(RTL_CORE)/Decode/DecodeStage.v \
	$(RTL_CORE)/Decode/Extend.v \
	\
	$(RTL_CORE)/Execute/ALU/ALUAdder.v \
	$(RTL_CORE)/Execute/ALU/barrelShifter.v \
	$(RTL_CORE)/Execute/ALU/carryLessMultiply.v \
	$(RTL_CORE)/Execute/ALU/countZero.v \
	$(RTL_CORE)/Execute/ALU/popCount.v \
	$(RTL_CORE)/Execute/ALU/ALU.v \
	$(RTL_CORE)/Execute/BranchDecision.v \
	$(RTL_CORE)/Execute/ExecuteStage.v \
	$(RTL_CORE)/Execute/callDetector.v \
	$(RTL_CORE)/Execute/pauseUnit.v \
	\
	$(RTL_CORE)/Fetch/DecompressController.v \
	$(RTL_CORE)/Fetch/DecompressUnit.v \
	$(RTL_CORE)/Fetch/FetchStage.v \
	$(RTL_CORE)/Fetch/InstructionLoadUnit.v \
	$(RTL_CORE)/Fetch/ReturnDetector.v \
	$(RTL_CORE)/Fetch/unAlignHandler.v \
	\
	$(RTL_CORE)/Memory/LoadStoreUnit.v \
	$(RTL_CORE)/Memory/MemoryStage.v \
	\
	$(RTL_CORE)/Multipication/Multipication1.v \
	$(RTL_CORE)/Multipication/Multipication2.v \
	$(RTL_CORE)/Multipication/MultipicationController.v \
	$(RTL_CORE)/Multipication/wallaceTree.v \
	\
	$(RTL_CORE)/PipeManagerUnit/PipeManagerUnit.v \
	$(RTL_CORE)/SelectWriteback/SelectWriteback.v \
	$(RTL_CORE)/WriteBack/WriteBackStage.v \
	\
	$(RTL_CORE)/SARV.v \
	\
	$(MODELS)/Clint/clint.v \
	$(MODELS)/Memory/InstructionMemory.v \
	$(MODELS)/Memory/DataMemory.v \
	$(MODELS)/UART/uart.v \
	$(MODELS)/SOC.v \
	\
	$(TB_DIR)/tb.v

COMMON_FLAGS := \
	--threads $(THREADS) \
	--timing \
	--sv \
	--top-module $(TOP) \
	-Wall \
	-Wno-fatal \
	-Wno-TIMESCALEMOD \
	-Wno-UNUSEDSIGNAL \
	-Wno-UNUSEDPARAM  \
	-Wno-DECLFILENAME

VERILATOR_FLAGS := --binary $(COMMON_FLAGS) \
	$(TRACE_FLAGS) \
	-O3 \
	-CFLAGS "-O3 -march=native -flto" \
	-LDFLAGS "-flto"

LINT_FLAGS := --lint-only $(COMMON_FLAGS)

.PHONY: all build run lint clean help

all: run

build: $(BIN)

$(BIN): $(SV_SOURCES)
	@mkdir -p $(OBJ_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) \
		--Mdir $(OBJ_DIR) \
		-o $(TOP) \
		$(SV_SOURCES)

run: build
	@echo "Running SARV simulation..."
	cd $(ROOT_DIR) && $(BIN) +verilator+seed+$(SEED)

lint:
	$(VERILATOR) $(LINT_FLAGS) $(SV_SOURCES)

clean:
	rm -rf $(BUILD_DIR)

help:
	@echo "SARV Verilator targets:"
	@echo "  make             Build and run simulation"
	@echo "  make build       Compile simulation"
	@echo "  make run         Run simulation"
	@echo "  make lint        Lint RTL and testbench"
	@echo "  make clean       Remove generated files"
	@echo "  make help        Show this message"