////////////////////////////////////////////////////////////////////////////////
// File      : dataMemoryModel.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-12-05 (last modified)
// Description:
//   Byte-addressable data memory model with configurable random latency.
//
//   ENABLE_DELAY = 0 : Zero latency
//   ENABLE_DELAY = 1 : Random latency between MIN_LAT and MAX_LAT
//
////////////////////////////////////////////////////////////////////////////////
module dataMemoryModel #(
	parameter MEM_SIZE     = 1024,
	parameter ENABLE_DELAY = 0,
	parameter MIN_LAT      = 1,
	parameter MAX_LAT      = 7
) (
	input wire 			clk,
	input wire 			rst,

	input wire 			readRequest,
	input wire 			writeRequest,
	input wire [ 1:0] 	accessType,
	input wire 			chipSelect,
	output wire			waitRequest,

	input wire [31:0] 	address,
	input wire [31:0] 	dataIn,
	output reg  [31:0] 	dataOut
);

	localparam BYTE      = 2'b00;
	localparam HALFWORD  = 2'b01;
	localparam WORD      = 2'b10;

	reg [7:0] memory [0:MEM_SIZE - 1];

	reg			readPending;
	reg [ 7:0]	readCount;
	reg [31:0]	readAddress;
	integer		readRandomValue;

	wire readRequestActive = readRequest & chipSelect;

	wire readWait;

	generate
		if (!ENABLE_DELAY) begin : READ_NO_DELAY
			assign readWait = 1'b0;
		end
		else begin : READ_RANDOM_DELAY

			initial begin
				if ((MIN_LAT < 1) || (MAX_LAT < MIN_LAT) || (MAX_LAT > 255)) begin
					$display("dataMemoryModel: Invalid read latency parameters");
					$finish;
				end
			end

			always @(posedge clk, posedge rst) begin
				if (rst) begin
					readPending	<= 1'b0;
					readCount	<= 8'd0;
					readAddress	<= 32'b0;
				end
				else if (readPending && (!readRequestActive || (address != readAddress))) begin
					readPending	<= 1'b0;
					readCount	<= 8'd0;
				end
				else if (!readPending && readRequestActive) begin
					readPending	<= 1'b1;
					readAddress	<= address;

					readRandomValue = $urandom_range(MAX_LAT, MIN_LAT);
					readCount <= readRandomValue - 1;
				end
				else if (readPending && (readCount != 8'd0)) begin
					readCount <= readCount - 1'b1;
				end
			end

			assign readWait = readRequestActive &
			                  (~readPending | (readAddress != address) | (readCount != 8'd0));

		end
	endgenerate

	reg			writePending;
	reg [ 7:0]	writeCount;
	reg [31:0]	writeAddress;
	integer		writeRandomValue;

	wire writeRequestActive = writeRequest & chipSelect;

	wire writeWait;

	generate
		if (!ENABLE_DELAY) begin : WRITE_NO_DELAY
			assign writeWait = 1'b0;
		end
		else begin : WRITE_RANDOM_DELAY

			always @(posedge clk, posedge rst) begin
				if (rst) begin
					writePending	<= 1'b0;
					writeCount		<= 8'd0;
					writeAddress	<= 32'b0;
				end
				else if (writePending && (!writeRequestActive || (address != writeAddress))) begin
					writePending	<= 1'b0;
					writeCount		<= 8'd0;
				end
				else if (!writePending && writeRequestActive) begin
					writePending	<= 1'b1;
					writeAddress	<= address;

					writeRandomValue = $urandom_range(MAX_LAT, MIN_LAT);
					writeCount <= writeRandomValue - 1;
				end
				else if (writePending && (writeCount != 8'd0)) begin
					writeCount <= writeCount - 1'b1;
				end
			end

			assign writeWait = writeRequestActive & (~writePending | (writeAddress != address) | (writeCount != 8'd0));

		end
	endgenerate

	assign waitRequest = readWait | writeWait;
	
	always @(readRequest, chipSelect, accessType, address) begin
		dataOut = 32'b0;

		if (readRequest & chipSelect) begin
			case (accessType)
				BYTE: begin
					dataOut = {24'b0, memory[address]};
				end

				HALFWORD: begin
					dataOut = {16'b0, memory[address + 1], memory[address]};
				end

				WORD: begin
					dataOut = {memory[address + 3], memory[address + 2], memory[address + 1], memory[address]};
				end

				default: begin
					dataOut = 32'b0;
				end
			endcase
		end
	end
	
	integer i;

	always @(posedge clk, posedge rst) begin
		if (rst) begin
			for (i = 0; i < MEM_SIZE; i = i + 1)
				memory[i] = 8'b0;
		end
		else if (writeRequest & chipSelect & ~waitRequest) begin
			case (accessType)
				BYTE: begin
					memory[address] <= dataIn[ 7: 0];
				end

				HALFWORD: begin
					memory[address    ] <= dataIn[ 7: 0];
					memory[address + 1] <= dataIn[15: 8];
				end

				WORD: begin
					memory[address    ] <= dataIn[ 7: 0];
					memory[address + 1] <= dataIn[15: 8];
					memory[address + 2] <= dataIn[23:16];
					memory[address + 3] <= dataIn[31:24];
				end

				default: begin
				end
			endcase
		end
	end

endmodule
