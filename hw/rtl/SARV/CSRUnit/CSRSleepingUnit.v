////////////////////////////////////////////////////////////////////////////////
// File      : CSRSleepingUnit.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-02-05 (last modified)
// Description:
//   
////////////////////////////////////////////////////////////////////////////////
module CSR_sleeping_unit (
	input  wire			clk,
	input  wire			rst,

	input  wire 		wfi,
	input  wire 		wakeUp,

	output reg 			stallCore
);

	reg	PS, NS;
	parameter WORKING = 1'b0, SLEEPING = 1'b1;

	always @(posedge clk, posedge rst) begin
		if (rst)
			PS <= WORKING;
		else
			PS <= NS;
	end
	
	always @(*) begin
		NS = PS;
		case (PS)
			WORKING : begin
				if (wfi)
					NS = SLEEPING;
			end
			SLEEPING : begin
				if (wakeUp)
					NS = WORKING;
			end
		endcase
	end

	always @(*) begin
		stallCore = 1'b0;
		case (PS)
			SLEEPING 	: begin
				if (!wakeUp)
					stallCore = 1'b1;
			end
			default: ;
		endcase
	end
endmodule
