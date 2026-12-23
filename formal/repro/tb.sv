////////////////////////////////////////////////////////////////////////////////
// File       : tb.sv
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   Testbench that reproduces the findings in simulation.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// Minimal testbench: SARV_Core with a zero-latency memory shared by both buses.
// Every store is printed with the cycle it happened in; a store to 0x7fc ends
// the run.
module tb;
	reg clk = 0, rst = 1;
	always #5 clk = ~clk;

	reg [7:0] mem [0:4095];
	wire [31:0] iaddr, daddr, dwdata;
	wire		iread, dread, dwrite, atomic;
	wire [ 1:0] dtype;
	wire [ 4:0] aop;
	wire [31:0] idata = {mem[(iaddr+3)&12'hfff], mem[(iaddr+2)&12'hfff], mem[(iaddr+1)&12'hfff], mem[iaddr&12'hfff]};
	wire [31:0] drdata = {mem[(daddr+3)&12'hfff], mem[(daddr+2)&12'hfff], mem[(daddr+1)&12'hfff], mem[daddr&12'hfff]};

	SARV_Core #(.ENABLE_CARRY_LESS_MULTIPLIER(1)) uut (
		.clk(clk), .rst(rst), .MEI(1'b0), .SEI(1'b0), .MTI(1'b0), .MSI(1'b0),
		.instructionMemoryAddress(iaddr), .instructionMemoryReadRequest(iread),
		.instructionMemoryData(idata), .instructionMemoryWaitRequest(1'b0),
		.instructionMemoryUnalignedAccess(iread & iaddr[1]),
		.memoryAddress(daddr), .memoryWriteData(dwdata), .memoryReadData(drdata),
		.memoryAccessType(dtype), .memoryWriteRequest(dwrite), .memoryReadRequest(dread),
		.memoryWaitRequest(1'b0), .mtimeData(32'd0), .mtimehData(32'd0),
		.atomic(atomic), .atomicOpcode(aop)
	);

	integer cycle = 0;
	always @(posedge clk) if (!rst) begin
		cycle <= cycle + 1;
		if (dwrite) begin
			if (daddr == 32'h7fc) $finish;
			$display("store %0d %0d %0d", daddr, dwdata, cycle);
			mem[daddr&12'hfff] <= dwdata[7:0];
			if (dtype != 0) mem[(daddr+1)&12'hfff] <= dwdata[15:8];
			if (dtype == 2) begin
				mem[(daddr+2)&12'hfff] <= dwdata[23:16];
				mem[(daddr+3)&12'hfff] <= dwdata[31:24];
			end
		end
		if (cycle > 3000) begin $display("timeout"); $finish; end
	end

	initial begin
		$readmemh("prog.hex", mem);
		repeat (3) @(posedge clk);
		#1 rst = 0;
	end
endmodule
