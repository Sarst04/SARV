////////////////////////////////////////////////////////////////////////////////
// File      : instruction_memory.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-12-05 (last modified)
// Description:
//   Dual-port instruction memory model 
//
////////////////////////////////////////////////////////////////////////////////
module instructionMemoryModel #(
	parameter MEM_SIZE    = 1024,
	parameter MIN_LAT_A   = 1,
	parameter MAX_LAT_A   = 0,
	parameter MIN_LAT_B   = 1,
	parameter MAX_LAT_B   = 0
) (
    input  wire 	   clk,
    input  wire 	   rst,

	// Port A
	input  wire		   readRequestA,
    input  wire [31:0] addrA,
	input  wire	[ 1:0] accessTypeA,
    output reg  [31:0] dataOutA,
	output wire		   waitRequestA,
	output wire		   unalignedAccessA,

	// Port B
	input  wire		   readRequestB,
	input  wire		   chipSelectB,
    input  wire [31:0] addrB,
	input  wire	[ 1:0] accessTypeB,
    output reg  [31:0] dataOutB,
	output wire		   waitRequestB
);

	randomDelayModel #(MIN_LAT_A, MAX_LAT_A) latencyA (
		.clk(clk),
		.rst(rst),
		.request(readRequestA),
		.address(addrA),
		.waitRequest(waitRequestA)
	);

	randomDelayModel #(MIN_LAT_B, MAX_LAT_B) latencyB (
		.clk(clk),
		.rst(rst),
		.request(readRequestB & chipSelectB),
		.address(addrB),
		.waitRequest(waitRequestB)
	);

	localparam BYTE 			= 2'b00;
	localparam HALFWORD 		= 2'b01;
	localparam WORD 			= 2'b10;
    
	reg [7:0] memory [0:MEM_SIZE-1];
	
	integer i;
	initial begin
		for (i = 0; i < MEM_SIZE; i = i + 1)
			memory[i] = 8'b0;
		$readmemh("sim/instruction.hex", memory);
	end

	assign unalignedAccessA = readRequestA & addrA[1];

	always @(readRequestA, addrA, accessTypeA) begin
		dataOutA = 32'b0;
		if (readRequestA) begin
			if (addrA[1]) begin
				dataOutA = {16'b0, memory[addrA + 1], memory[addrA]};
			end else begin
				case (accessTypeA)
					BYTE : begin
						dataOutA = {24'b0, memory[addrA]};
					end
					HALFWORD : begin
						dataOutA = {16'b0, memory[addrA + 1], memory[addrA]};
					end
					WORD : begin
						dataOutA = {memory[addrA + 3], memory[addrA + 2], memory[addrA + 1], memory[addrA]};
					end
				endcase
			end
		end
	end

	always @(readRequestB, addrB, accessTypeB) begin
		dataOutB = 32'b0;
		if (readRequestB) begin
			case (accessTypeB)
				BYTE : begin
					dataOutB = {24'b0, memory[addrB]};
				end
				HALFWORD : begin
					dataOutB = {16'b0, memory[addrB + 1], memory[addrB]};
				end
				WORD : begin
					dataOutB = {memory[addrB + 3], memory[addrB + 2], memory[addrB + 1], memory[addrB]};
				end
			endcase
		end
	end

endmodule