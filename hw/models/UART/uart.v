////////////////////////////////////////////////////////////////////////////////
// File      : uart.v
// Description:
//   Simulation-only UART model, connected to the simulator's stdin/stdout.
//   Offset 0x0  DATA    write: print a character / read: received character
//   Offset 0x4  STATUS  read: bit0 = received character ready
//   A character is fetched only when software polls STATUS, so output is never
//   blocked by the wait for input. That wait pauses the whole simulation.
////////////////////////////////////////////////////////////////////////////////
module uartModel(
	input  wire			clk,
	input  wire			rst,

	// Control signal
	input  wire			readRequest,
	input  wire			writeRequest,
	input  wire			chipSelect,
	input  wire			stall,			// an access takes effect only when not stalled

	// Data signal
	input  wire [31:0]	address,
	input  wire [31:0]	dataIn,
	output wire [31:0]	dataOut
);
	localparam	DATA_OFFSET		= 32'h0;
	localparam	STATUS_OFFSET	= 32'h4;
	localparam	STDIN			= 32'h8000_0000;

	reg			rxValid;
	reg [ 7:0]	rxData;
	integer		rxChar;

	// transmit
	always @(posedge clk) begin
		if (chipSelect && writeRequest && !stall && address == DATA_OFFSET) begin
			$write("%c", dataIn[7:0]);
			if (dataIn[7:0] == 8'h0a) 
				$fflush();
		end
	end

	// receive
	always @(posedge clk, posedge rst) begin
		if (rst) begin
			rxValid	<= 1'b0;
			rxData	<= 8'b0;
		end
		else if (chipSelect && readRequest && !stall) begin
			if (address == STATUS_OFFSET && !rxValid) begin
				$fflush();
				/* verilator lint_off BLKSEQ */
				rxChar = $fgetc(STDIN);
				/* verilator lint_on BLKSEQ */
				if (rxChar == -1) begin
					$write("\n[UART] end of input\n");
					$finish;
				end
				rxData	<= rxChar[7:0];
				rxValid	<= 1'b1;
			end
			else if (address == DATA_OFFSET)
				rxValid	<= 1'b0;
		end
	end

	assign dataOut	= (address == STATUS_OFFSET)	? {31'b0, rxValid} :
					  (address == DATA_OFFSET)		? {24'b0, rxData} :
					  32'b0;

endmodule
