////////////////////////////////////////////////////////////////////////////////
// File      : RandomDelay.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-12-05
// Description:
//   Simulation-only random latency generator for one memory channel
//
////////////////////////////////////////////////////////////////////////////////
module randomDelayModel #(
	parameter MIN_LAT = 1,
	parameter MAX_LAT = 0
) (
	input  wire 		clk,
	input  wire 		rst,
	input  wire 		request,
	input  wire [31:0]	address,
	output wire 		waitRequest
);
	generate
		if (MAX_LAT == 0) begin : ZERO_LATENCY
			assign waitRequest = 1'b0;
		end else begin : RANDOM_LATENCY
			localparam LOW_LAT = (MIN_LAT < 1) ? 1 : MIN_LAT;

			initial begin
				if ((MAX_LAT < LOW_LAT) || (MAX_LAT > 255)) begin
					$display("randomDelayModel: need 1 <= MIN_LAT <= MAX_LAT <= 255");
					$finish;
				end
			end

			integer		randomValue;
			reg			pend;
			reg  [ 7:0]	cnt;
			reg			done_r;
			reg  [31:0]	addr_q;
			wire		match = (address == addr_q);

			always @(posedge clk, posedge rst) begin
				if (rst) begin
					pend	<= 1'b0;
					cnt		<= 8'd0;
					done_r	<= 1'b0;
					addr_q	<= 32'b0;
				end
				else if (pend && (!request || !match)) begin
					// access withdrawn or replaced while pending
					pend	<= 1'b0;
					cnt		<= 8'd0;
					done_r	<= 1'b0;
				end
				else if (done_r) begin
					done_r	<= 1'b0;
					pend	<= 1'b0;
				end
				else if (!pend && request) begin
					pend	<= 1'b1;
					addr_q	<= address;
					randomValue = $urandom_range(MAX_LAT, LOW_LAT);
					if (randomValue == 1) begin
						done_r	<= 1'b1;
						cnt		<= 8'd0;
					end else begin
						cnt		<= randomValue[7:0] - 8'd1;
					end
				end
				else if (pend && cnt != 8'd0) begin
					if (cnt == 8'd1) begin
						done_r	<= 1'b1;
						cnt		<= 8'd0;
					end else begin
						cnt		<= cnt - 8'd1;
					end
				end
			end

			assign waitRequest = request & ~(done_r & match);
		end
	endgenerate
endmodule