////////////////////////////////////////////////////////////////////////////////
// File       : rvfi_sarv_intr_check.sv
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   mepc check on interrupt entry.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// The first instruction of an M-mode interrupt handler must see mepc equal to
// the next-PC of the last instruction retired before the interrupt.
module rvfi_sarv_intr_check (
	input clock, reset, check,
	`RVFI_INPUTS
);
	reg [31:0] expect_pc;
	reg		   expect_valid = 0;

	always @* begin
		if (!reset && check) begin
			assume (rvfi_valid && rvfi_intr && rvfi_mode == 3 && expect_valid);
			assert (rvfi_csr_mepc_rdata == expect_pc);
		end
	end

	always @(posedge clock) begin
		if (!reset && rvfi_valid) begin
			expect_pc    <= rvfi_pc_wdata;
			expect_valid <= 1;
		end
	end
endmodule
