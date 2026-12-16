# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Firmware build rules.
# Project       : MicroPython on SARV
# =============================================================================
SELF_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
ROOT     := $(abspath $(SELF_DIR)/..)

ifeq ($(wildcard $(MPY_DIR)/py/mkenv.mk),)
$(error MicroPython not found in '$(MPY_DIR)'. Run 'make fetch' or set MPY_DIR=/path/to/micropython)
endif
TOP := $(MPY_DIR)

# Target configuration
ROM_KB    ?= 512
RAM_KB    ?= 256
STACK_KB  ?= 16
CPU_HZ    ?= 847457627
OPT       ?= -Os
WERROR    ?= 0

# Toolchain
ifeq ($(origin CROSS_COMPILE),undefined)
ifdef CROSS
CROSS_COMPILE := $(CROSS)
else
CROSS_COMPILE := $(firstword $(foreach p,riscv32-unknown-elf- riscv64-unknown-elf- riscv-none-elf- riscv64-linux-gnu-,$(if $(shell command -v $(p)gcc 2>/dev/null),$(p))))
endif
endif
ifeq ($(CROSS_COMPILE),)
$(error No RISC-V GCC found. Install gcc-riscv64-unknown-elf or set CROSS_COMPILE=<prefix>)
endif

# Build for SARV's ISA; use the plain rv32i multilib for libc/libm/libgcc.
ARCH    := -march=rv32i_zmmul_zicsr_zca_zcb_zba_zbb_zbs -mabi=ilp32
LIBARCH := -march=rv32i -mabi=ilp32

ifneq ($(findstring /,$(shell $(CROSS_COMPILE)gcc -print-file-name=picolibc.specs 2>/dev/null)),)
LIBC_SPECS := -specs=picolibc.specs
LIBC_NAME  := picolibc
else
LIBC_SPECS :=
LIBC_NAME  := newlib
endif
LIBS_DIR := $(shell $(CROSS_COMPILE)gcc $(LIBARCH) $(LIBC_SPECS) -print-multi-directory 2>/dev/null)
ifneq ($(LIBS_DIR),rv32i/ilp32)
$(warning libraries come from multilib '$(LIBS_DIR)', not rv32i/ilp32; the ISA check after linking will tell if that matters)
endif

PYTHON ?= python3

# Keep all port-generated objects under this port's build directory.
BUILD := $(SELF_DIR)build/fw

include $(TOP)/py/mkenv.mk
QSTR_DEFS = include/qstrdefsport.h
vpath mpconfigport.h include
include $(TOP)/py/py.mk
include $(TOP)/extmod/extmod.mk

ROM_BYTES   := $(shell echo $$(($(ROM_KB) * 1024)))
RAM_BYTES   := $(shell echo $$(($(RAM_KB) * 1024)))
STACK_BYTES := $(shell echo $$(($(STACK_KB) * 1024)))

INC     += -Iinclude -I$(TOP) -I$(BUILD)
CFLAGS  += $(INC) $(ARCH) $(LIBC_SPECS) -std=gnu99 $(OPT) -g -Wall \
           -mstrict-align -ffunction-sections -fdata-sections \
           -DSARV_CPU_HZ=$(CPU_HZ)u
ifeq ($(WERROR),1)
CFLAGS  += -Werror
endif
AFLAGS  += $(ARCH)
LDFLAGS += $(LIBARCH) $(LIBC_SPECS) -nostartfiles -nostdlib -T linker/sarv.ld \
           -Wl,--defsym=__rom_length=$(ROM_BYTES) \
           -Wl,--defsym=__ram_length=$(RAM_BYTES) \
           -Wl,--defsym=__stack_length=$(STACK_BYTES) \
           -Wl,--gc-sections -Wl,-Map=$(BUILD)/firmware.map
LIBS     = -Wl,--start-group -lm -lc -lgcc -Wl,--end-group

SRC_C = \
	src/main.c \
	src/mphalport.c \
	src/stubs.c \
	src/trap.c \
	shared/readline/readline.c \
	shared/runtime/gchelper_native.c \
	shared/runtime/pyexec.c \
	shared/runtime/stdout_helpers.c \
	shared/runtime/sys_stdio_mphal.c

SRC_S = \
	src/startup.S \
	shared/runtime/gchelper_rv32i.s

SRC_QSTR += $(SRC_C)

CONFIG_HASH := $(firstword $(shell printf '%s' '$(CFLAGS) $(LDFLAGS) $(SRC_C)' | cat - include/*.h firmware.mk | md5sum))
ifneq ($(CONFIG_HASH),$(shell cat $(BUILD)/.config-hash 2>/dev/null))
$(shell rm -rf $(BUILD); mkdir -p $(BUILD); echo $(CONFIG_HASH) > $(BUILD)/.config-hash)
endif

OBJ = $(PY_O) \
      $(addprefix $(BUILD)/, $(SRC_C:.c=.o)) \
      $(addprefix $(BUILD)/, $(patsubst %.s,%.o,$(SRC_S:.S=.o)))

ELF  := $(BUILD)/firmware.elf
HEX  := $(ROOT)/sim/instruction.hex
DUMP := $(BUILD)/firmware.dump

.PHONY: all disasm size
all: $(HEX)
	@echo "Built $(HEX)  ($(CROSS_COMPILE)gcc, $(LIBC_NAME) $(LIBS_DIR), ROM $(ROM_KB)K, RAM $(RAM_KB)K, $(CPU_HZ) Hz)"

$(ELF): $(OBJ) linker/sarv.ld
	$(ECHO) "LINK $@"
	$(Q)mkdir -p $(@D)
	$(Q)$(CC) $(LDFLAGS) -o $@ $(OBJ) $(LIBS)
	$(Q)$(SIZE) $@
	$(Q)$(PYTHON) scripts/check_isa.py $(CROSS_COMPILE)objdump $@

$(HEX): $(ELF)
	$(Q)mkdir -p $(@D)
	$(ECHO) "HEX $@"
	$(Q)$(OBJCOPY) -O verilog $< $@

disasm: $(ELF)
	$(Q)$(CROSS_COMPILE)objdump -d -M no-aliases $< > $(DUMP)
	@echo "Wrote $(DUMP)"

size: $(ELF)
	$(Q)$(SIZE) $<

include $(TOP)/py/mkrules.mk
