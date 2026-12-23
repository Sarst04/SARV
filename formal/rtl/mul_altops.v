////////////////////////////////////////////////////////////////////////////////
// File       : mul_altops.v
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   Multiplier substitute returning the riscv-formal ALTOPS values.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// Formal-only replacement for multipication1/multipication2
// (riscv-formal RISCV_FORMAL_ALTOPS). A 32x32 multiplier is out of reach for
// bounded model checking, so each MUL* computes a cheap stand-in function.
// Pipeline control, hazards and forwarding of multiplies are still verified;
// the multiplier arithmetic is NOT.
module multipication1 (
	input  wire			clk,
	input  wire			rst,
	input  wire [ 1:0]	mulOpCode_X1_i,
	input  wire			mulEn_X1_i,
	output wire			wordSelect_X1_o,
	output wire			mulEn_X1_o,
	input  wire [31:0]	rs1Data_X1_i,
	input  wire [31:0]	rs2Data_X1_i,
	output wire [63:0]	wallaceSum_X1_o,
	output wire [63:0]	wallaceCarry_X1_o
);
	wire [31:0] sum  = rs1Data_X1_i + rs2Data_X1_i;
	wire [31:0] diff = rs1Data_X1_i - rs2Data_X1_i;

	wire [31:0] result = (mulOpCode_X1_i == 2'b00) ? sum  ^ 32'h5876063e :	// MUL
						 (mulOpCode_X1_i == 2'b01) ? sum  ^ 32'hf6583fb7 :	// MULH
						 (mulOpCode_X1_i == 2'b10) ? diff ^ 32'hecfbe137 :	// MULHSU
													 sum  ^ 32'h949ce5e8;	// MULHU

	assign wordSelect_X1_o		= 1'b0;
	assign mulEn_X1_o			= mulEn_X1_i;
	assign wallaceSum_X1_o		= {32'b0, result};
	assign wallaceCarry_X1_o	= 64'b0;
endmodule

module multipication2 (
	input  wire			clk,
	input  wire			rst,
	input  wire			wordSelect_X2_i,
	input  wire			mulEn_X2_i,
	input  wire [63:0]	wallaceSum_X2_i,
	input  wire [63:0]	wallaceCarry_X2_i,
	output wire [31:0]	mulResult_X2_o
);
	assign mulResult_X2_o = mulEn_X2_i ? wallaceSum_X2_i[31:0] : 32'b0;
endmodule
