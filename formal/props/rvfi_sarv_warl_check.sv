////////////////////////////////////////////////////////////////////////////////
// File       : rvfi_sarv_warl_check.sv
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   WARL write behaviour of mstatus, mtvec and mepc.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// WARL write behaviour of mstatus, mtvec and mepc.
//
// riscv-formal's csrw check requires every written bit to stick, so it cannot
// describe registers with read-only bits. This check takes its place for the
// three registers that have them. The masks are those of CSRUnit.v.
module rvfi_sarv_warl_check (
	input clock, reset, check,
	`RVFI_INPUTS
);
	wire		is_csr = rvfi_valid && !rvfi_trap && rvfi_insn[6:0] == 7'h73 && rvfi_insn[13:12] != 0;
	wire		writes = rvfi_insn[13:12] == 2'b01 || rvfi_insn[19:15] != 0;
	wire [31:0] arg    = rvfi_insn[14] ? {27'b0, rvfi_insn[19:15]} : rvfi_rs1_rdata;
	wire [11:0] addr   = rvfi_insn[31:20];

	function [31:0] written(input [31:0] old);
		written = !writes					? old :
				  rvfi_insn[13:12] == 2'b01	? arg :
				  rvfi_insn[13:12] == 2'b10	? old | arg :
											  old & ~arg;
	endfunction

	localparam [31:0] MSTATUS_WMASK = 32'h0062_19AA;
	wire [31:0] mstatus_new    = written(rvfi_csr_mstatus_rdata);
	wire [31:0] mstatus_masked = (mstatus_new & MSTATUS_WMASK) | (rvfi_csr_mstatus_rdata & ~MSTATUS_WMASK);
	// MPP = 2'b10 is reserved: the field keeps its old value
	wire [31:0] mstatus_exp    = mstatus_masked[12:11] != 2'b10 ? mstatus_masked :
		{mstatus_masked[31:13], rvfi_csr_mstatus_rdata[12:11], mstatus_masked[10:0]};

	always @* begin
		if (!reset && is_csr) begin
			if (addr == 12'h300)
				assert (rvfi_csr_mstatus_wdata == mstatus_exp);
			if (addr == 12'h305)
				assert (rvfi_csr_mtvec_wdata == (writes ? written(rvfi_csr_mtvec_rdata) & 32'hFFFF_FFFD : rvfi_csr_mtvec_rdata));
			if (addr == 12'h341)
				assert (rvfi_csr_mepc_wdata == (writes ? written(rvfi_csr_mepc_rdata) & 32'hFFFF_FFFE : rvfi_csr_mepc_rdata));
		end
	end
endmodule
