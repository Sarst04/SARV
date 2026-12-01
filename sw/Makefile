################################################################################
# File       : Makefile
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-2
# Description: 
#
# Revisions:
#   2026-12-2 - Initial release
################################################################################

CROSS   ?= riscv32-unknown-elf-
CC       = $(CROSS)gcc
OBJCOPY  = $(CROSS)objcopy
OBJDUMP  = $(CROSS)objdump
SIZE     = $(CROSS)size

ARCH    ?= rv32i_zicsr_zifencei_zmmul
ABI     ?= ilp32
OPT     ?= -O2

BUILD_DIR := build
SIM_DIR   := ../sim

INCLUDES := -IHal/include

CFLAGS  = -march=$(ARCH) -mabi=$(ABI) $(OPT) -g \
          -ffreestanding -fno-common -Wall -Wextra \
          -Wno-unused-parameter \
          $(INCLUDES)

ASFLAGS = -march=$(ARCH) -mabi=$(ABI) $(INCLUDES)

LDFLAGS = -march=$(ARCH) -mabi=$(ABI) \
          -T common/linker/linker.ld -nostdlib -nostartfiles \
          -Wl,-m,elf32lriscv -Wl,-e,_start -Wl,-Map=$(BUILD_DIR)/program.map

# Sources
SRCS := common/startup/startup.c \
        common/trap_handler.c \
        baremetal/main.c \
        Hal/src/uart.c \
        Hal/src/printf.c

OBJS := $(patsubst %.c,$(BUILD_DIR)/%.o,$(SRCS))

# Outputs
ELF  := $(BUILD_DIR)/instruction.elf
HEX  := $(SIM_DIR)/instruction.hex
DUMP := $(BUILD_DIR)/instruction.dump
DIS  := $(SIM_DIR)/instruction.disasm

.PHONY: all clean disasm size

all: $(HEX) $(DIS)
	@echo "✅ Build complete: $(ELF)"
	@echo "   Arch: $(ARCH)  ABI: $(ABI)  Opt: $(OPT)"

$(BUILD_DIR)/%.o: %.c
	@mkdir -p $(@D)
	@echo "🔧 CC  $<"
	@$(CC) $(CFLAGS) -c $< -o $@

$(ELF): $(OBJS)
	@mkdir -p $(@D)
	@echo "🔗 LD  $@"
	@$(CC) $(LDFLAGS) $^ -lgcc -o $@

$(HEX): $(ELF)
	@mkdir -p $(SIM_DIR)
	@echo "📦 OBJCOPY $@"
	@$(OBJCOPY) -O verilog $< $@
	@$(OBJDUMP) -d -M no-aliases $< > $(DUMP)
	@echo "Built $(HEX)"

$(DIS): $(ELF)
	@mkdir -p $(SIM_DIR)
	@echo "📄 OBJDUMP $@"
	@$(OBJDUMP) -d -S $< > $@

disasm: $(DIS)

size: $(ELF)
	@$(SIZE) $<

clean:
	@echo "Cleaning..."
	@rm -rf $(BUILD_DIR)
	@rm -f $(SIM_DIR)/instruction.hex $(SIM_DIR)/instruction.disasm
	@echo " Done"