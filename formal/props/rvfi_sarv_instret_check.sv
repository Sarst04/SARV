////////////////////////////////////////////////////////////////////////////////
// File       : rvfi_sarv_instret_check.sv
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   minstret against the number of retired instructions.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// A read of minstret must return the number of instructions retired before the
// reading instruction (ECALL/EBREAK/illegal instructions do not retire).
// Assumes software has not written minstret or mcountinhibit.
module rvfi_sarv_instret_check (
	input clock, reset, check,
	`RVFI_INPUTS
);
	reg [63:0] retired = 0;

	wire is_csr   = rvfi_insn[6:0] == 7'h73 && rvfi_insn[13:12] != 0;
	wire [11:0] a = rvfi_insn[31:20];

	always @* begin
		if (!reset && rvfi_valid && is_csr)
			assume (a != 12'h320 && a != 12'hB82 && (a != 12'hB02 || (rvfi_insn[13] && rvfi_insn[19:15] == 0)));
		if (!reset && check) begin
			assume (rvfi_valid && is_csr && a == 12'hB02 && !rvfi_trap);
			assert (rvfi_csr_minstret_rdata == retired);
		end
	end

	always @(posedge clock) begin
		if (!reset && rvfi_valid && !rvfi_trap)
			retired <= retired + 1;
	end
endmodule
