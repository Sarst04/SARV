////////////////////////////////////////////////////////////////////////////////
// File      : instruction_memory.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-12-05 (last modified)
// Description:
//   Dual-port instruction memory model with configurable random latency
//   and unaligned access handling.
//
////////////////////////////////////////////////////////////////////////////////
module instructionMemoryModel #(
	parameter MEM_SIZE                = 1024,
	parameter INIT_FILE               = "instruction.hex",
	parameter ENABLE_DELAY            = 0,
	parameter MIN_LAT                 = 1,
	parameter MAX_LAT                 = 7,
	parameter ENABLE_UNALIGNED_ACCESS = 1
) (
	input wire 			clk,
	input wire 			rst,

	input wire 			readRequestA,
	input wire [31:0] 	addrA,
	input wire [ 1:0] 	accessTypeA,
	output reg  [31:0] 	dataOutA,
	output wire			waitRequestA,
	output wire			unalignedAccessA,

	input wire 			readRequestB,
	input wire 			chipSelectB,
	input wire [31:0] 	addrB,
	input wire [ 1:0] 	accessTypeB,
	output reg  [31:0] 	dataOutB,
	output wire			waitRequestB
);

	localparam BYTE      = 2'b00;
	localparam HALFWORD  = 2'b01;
	localparam WORD      = 2'b10;

	reg [7:0] memory [0:MEM_SIZE - 1];

	integer i;

	initial begin
		for (i = 0; i < MEM_SIZE; i = i + 1)
			memory[i] = 8'b0;

		if (INIT_FILE != "") begin
			$display("[IMEM] Loading %s", INIT_FILE);
			$readmemh(INIT_FILE, memory);
		end

		if (ENABLE_DELAY) begin
			if ((MIN_LAT < 1) || (MAX_LAT < MIN_LAT) || (MAX_LAT > 255)) begin
				$display("instructionMemoryModel: Invalid latency parameters");
				$finish;
			end
		end
	end

	reg			pendingA;
	reg [ 7:0]	countA;
	reg [31:0]	addressA;
	integer		randomValueA;

	wire waitA;

	generate
		if (!ENABLE_DELAY) begin : PORT_A_NO_DELAY
			assign waitA = 1'b0;
		end
		else begin : PORT_A_RANDOM_DELAY

			always @(posedge clk, posedge rst) begin
				if (rst) begin
					pendingA	<= 1'b0;
					countA		<= 8'd0;
					addressA	<= 32'b0;
				end
				else if (pendingA && (!readRequestA || (addrA != addressA))) begin
					pendingA	<= 1'b0;
					countA		<= 8'd0;
				end
				else if (!pendingA && readRequestA) begin
					pendingA	<= 1'b1;
					addressA	<= addrA;

					randomValueA = $urandom_range(MAX_LAT, MIN_LAT);
					countA <= randomValueA - 1;
				end
				else if (pendingA && (countA != 8'd0)) begin
					countA <= countA - 1'b1;
				end
			end

			assign waitA = readRequestA &
			               (~pendingA | (addressA != addrA) | (countA != 8'd0));

		end
	endgenerate

	assign waitRequestA = waitA;

	reg			pendingB;
	reg [ 7:0]	countB;
	reg [31:0]	addressB;
	integer		randomValueB;

	wire readRequestActiveB = readRequestB & chipSelectB;

	wire waitB;

	generate
		if (!ENABLE_DELAY) begin : PORT_B_NO_DELAY
			assign waitB = 1'b0;
		end
		else begin : PORT_B_RANDOM_DELAY

			always @(posedge clk, posedge rst) begin
				if (rst) begin
					pendingB	<= 1'b0;
					countB		<= 8'd0;
					addressB	<= 32'b0;
				end
				else if (pendingB && (!readRequestActiveB || (addrB != addressB))) begin
					pendingB	<= 1'b0;
					countB		<= 8'd0;
				end
				else if (!pendingB && readRequestActiveB) begin
					pendingB	<= 1'b1;
					addressB	<= addrB;

					randomValueB = $urandom_range(MAX_LAT, MIN_LAT);
					countB <= randomValueB - 1;
				end
				else if (pendingB && (countB != 8'd0)) begin
					countB <= countB - 1'b1;
				end
			end

			assign waitB = readRequestActiveB &
			               (~pendingB | (addressB != addrB) | (countB != 8'd0));

		end
	endgenerate

	assign waitRequestB = waitB;

	generate
		if (ENABLE_UNALIGNED_ACCESS) begin : UNALIGNED_ACCESS_ENABLED
			assign unalignedAccessA = readRequestA & addrA[1];
		end
		else begin : UNALIGNED_ACCESS_DISABLED
			assign unalignedAccessA = 1'b0;
		end
	endgenerate

	always @(readRequestA, addrA, accessTypeA) begin
		dataOutA = 32'b0;

		if (readRequestA) begin
			if (ENABLE_UNALIGNED_ACCESS && addrA[1]) begin
				dataOutA = {16'b0, memory[addrA + 1], memory[addrA]};
			end
			else begin
				case (accessTypeA)
					BYTE: begin
						dataOutA = {24'b0, memory[addrA]};
					end

					HALFWORD: begin
						dataOutA = {16'b0, memory[addrA + 1], memory[addrA]};
					end

					WORD: begin
						dataOutA = {memory[addrA + 3], memory[addrA + 2],
						            memory[addrA + 1], memory[addrA]};
					end

					default: begin
						dataOutA = 32'b0;
					end
				endcase
			end
		end
	end

	always @(readRequestB, chipSelectB, addrB, accessTypeB) begin
		dataOutB = 32'b0;

		if (readRequestB & chipSelectB) begin
			case (accessTypeB)
				BYTE: begin
					dataOutB = {24'b0, memory[addrB]};
				end

				HALFWORD: begin
					dataOutB = {16'b0, memory[addrB + 1], memory[addrB]};
				end

				WORD: begin
					dataOutB = {memory[addrB + 3], memory[addrB + 2], memory[addrB + 1], memory[addrB]};
				end

				default: begin
					dataOutB = 32'b0;
				end
			endcase
		end
	end

endmodule
