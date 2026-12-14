"""riscv-dv (PyFlow / pygen) target description of SARV.

"""

import math
from pygen_src.riscv_instr_pkg import (privileged_reg_t, satp_mode_t, riscv_instr_group_t,
                                       mtvec_mode_t, privileged_mode_t, riscv_instr_name_t)

# Processor feature configuration

XLEN = 32

# No address translation
SATP_MODE = satp_mode_t.BARE

# Machine mode only (supervisor/user mode need the privilege flow of riscv-dv, not enabled here)
supported_privileged_mode = [privileged_mode_t.MACHINE_MODE]

# SARV has no divider (Zmmul)
unsupported_instr = [riscv_instr_name_t.DIV, riscv_instr_name_t.DIVU,
                     riscv_instr_name_t.REM, riscv_instr_name_t.REMU]

supported_isa = [riscv_instr_group_t.RV32I, riscv_instr_group_t.RV32M, riscv_instr_group_t.RV32C]

# Exceptions are always taken at BASE; interrupts are never enabled by these tests
supported_interrupt_mode = [mtvec_mode_t.DIRECT]

max_interrupt_vector_num = 16

support_pmp = 0
support_debug_mode = 0
support_umode_trap = 0
support_sfence = 0

# keep the generated loads/stores naturally aligned
support_unaligned_load_store = 0

# GPR setting
NUM_FLOAT_GPR = 32
NUM_GPR = 32
NUM_VEC_GPR = 32

# Vector extension configuration (unused)
VECTOR_EXTENSION_ENABLE = 0
VLEN = 512
ELEN = 32
SELEN = 8
VELEN = int(math.log(ELEN) // math.log(2)) - 3
MAX_LMUL = 8

# Multi-harts configuration
NUM_HARTS = 1

# Privileged CSR implementation
# misa/mvendorid/marchid/mimpid/mcounteren are left out on purpose: they are read-only or WARL with
# implementation-specific values, which a differential test against Spike must not depend on.
implemented_csr = [privileged_reg_t.MHARTID,   # Hardware thread ID (read by the boot code)
                   privileged_reg_t.MSTATUS,   # Machine status
                   privileged_reg_t.MIE,       # Machine interrupt-enable register
                   privileged_reg_t.MTVEC,     # Machine trap-handler base address
                   privileged_reg_t.MSCRATCH,  # Scratch register for machine trap handlers
                   privileged_reg_t.MEPC,      # Machine exception program counter
                   privileged_reg_t.MCAUSE,    # Machine trap cause
                   privileged_reg_t.MTVAL,     # Machine bad address or instruction
                   privileged_reg_t.MIP        # Machine interrupt pending
                   ]

# Implementation-specific custom CSRs
custom_csr = []
