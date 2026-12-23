////////////////////////////////////////////////////////////////////////////////
// File       : rvfi_sarv_mem_check.sv
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   Empty checker file used by the imem and dmem jobs.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// Placeholder checker for the imem_ch0 / dmem_ch0 jobs. Their assertions live in
// wrapper.sv, because they also have to constrain the memory on the core's bus.
module rvfi_sarv_mem_check (
	input clock, reset, check,
	`RVFI_INPUTS
);
endmodule
