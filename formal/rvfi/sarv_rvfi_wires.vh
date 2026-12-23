////////////////////////////////////////////////////////////////////////////////
// File       : sarv_rvfi_wires.vh
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   RVFI port connections used by the trace logic.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// Internal taps used by sarv_rvfi.vh. Included near the top of SARV_Core
// (by prepare.py, in the generated copy only).
`ifdef RISCV_FORMAL
	wire [31:0] rvf_insn_F;
	wire [ 1:0] rvf_priv;
	wire		rvf_raiseInterrupt, rvf_ecall, rvf_ebreak;
	wire [31:0] rvf_mstatus, rvf_mtvec, rvf_mscratch, rvf_mepc, rvf_mcause, rvf_mtval;
	wire [63:0] rvf_mcycle, rvf_minstret;
	wire		rvf_mstatus_we, rvf_mtvec_we, rvf_mscratch_we, rvf_mepc_we, rvf_mcause_we, rvf_mtval_we;
	wire [ 1:0] rvf_mcycle_we, rvf_minstret_we;		// {high, low}
`endif
