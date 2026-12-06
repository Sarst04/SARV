////////////////////////////////////////////////////////////////////////////////
// File      : tb_verif.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-12-06 (last modified)
// Description:
//  * UART  : a write to 0x1000_0000 prints the low byte as a character.
//  * END   : a write to 0x2000_0000 ends the simulation (same as hw/tb/tb.v).
//  * SIG   : on exit, SIG_WORDS words starting at SIG_BASE are written to the
//            file given by +sig=<file> (one 8-digit hex word per line), in the
//            same format Spike's +signature option produces.
//            The data is captured from the core's data bus (no dependence on
//            memory-model internals).  Define SIG_FROM_MEM to read it from
//            soc.DataMem.memory instead.
//  * +timeout=<ticks> : watchdog (default 20,000,000 ticks); prints TB_TIMEOUT.
//
// Keep SIG_BASE/SIG_WORDS in sync with ld/*.ld.
////////////////////////////////////////////////////////////////////////////////
module tb;
	localparam [31:0] SIG_BASE  = 32'h8000_1000;
	localparam        SIG_WORDS = 128;
	localparam [31:0] UART_ADDR   = 32'h1000_0000;
	localparam [31:0] SIMEND_ADDR = 32'h2000_0000;

	reg clk;
	reg rst;
	reg MEI;
	reg SEI;
	reg MSI;

	SOC soc(
		.clk(clk),
		.rst(rst),
		.MEI(MEI),
		.MSI(MSI),
		.SEI(SEI)
	);

	initial begin
		clk = 0;
		forever #1 clk = ~clk;
	end

	integer timeout_ticks;
	initial begin
		if (!$value$plusargs("timeout=%d", timeout_ticks)) timeout_ticks = 20_000_000;
		rst = 1; MEI = 0; MSI = 0; SEI = 0;
		#20 rst = 0;
		#(timeout_ticks);
		$display("TB_TIMEOUT");
		$finish;
	end

	wire wr_fire = soc.MemoryWriteRequest && !soc.Core.stall_MX;

	always @(posedge clk) begin
		if (wr_fire && soc.MemoryAddress == UART_ADDR)
			$write("%c", soc.MemoryWriteData[7:0]);
		if (wr_fire && soc.MemoryAddress == SIMEND_ADDR) begin
			$write("\nSimulation ended by write to end address at %0t\n", $time);
			$finish;
		end
	end

	`ifdef TB_TRACE
		// debug: print every committed data-bus write (build with VFLAGS=+define+TB_TRACE)
		always @(posedge clk)
			if (wr_fire) $display("WR %0t addr=%08x data=%08x type=%0d", $time, soc.MemoryAddress, soc.MemoryWriteData, soc.MemoryAccessType);
	`endif

	`ifdef TB_TRACE_REGS
		// debug: print every register write at write-back (build with VFLAGS=+define+TB_TRACE_REGS)
		always @(posedge clk)
			if (soc.Core.regWrite_W_i && !soc.Core.stall_W && soc.Core.rd_W_i != 5'd0)
				$display("RW x%0d %08x", soc.Core.rd_W_i, soc.Core.writeBackResult_W_i);
	`endif

	reg [7:0] sig_mem [0:SIG_WORDS*4-1];
	integer k;
	initial for (k = 0; k < SIG_WORDS*4; k = k + 1) sig_mem[k] = 8'h00;

	`ifndef SIG_FROM_MEM
		wire [31:0] off = soc.MemoryAddress - SIG_BASE;
		wire        in_sig = (soc.MemoryAddress >= SIG_BASE) && (off < SIG_WORDS*4);
		always @(posedge clk) begin
			if (wr_fire && in_sig) begin
				case (soc.MemoryAccessType)
					2'b00: sig_mem[off] <= soc.MemoryWriteData[7:0];
					2'b01: begin
						sig_mem[off]   <= soc.MemoryWriteData[7:0];
						sig_mem[off+1] <= soc.MemoryWriteData[15:8];
					end
					2'b10: begin
						sig_mem[off]   <= soc.MemoryWriteData[7:0];
						sig_mem[off+1] <= soc.MemoryWriteData[15:8];
						sig_mem[off+2] <= soc.MemoryWriteData[23:16];
						sig_mem[off+3] <= soc.MemoryWriteData[31:24];
					end
					default: ;
				endcase
			end
		end
	`endif

	integer fd, w;
	reg [31:0] v;
	reg [1023:0] sigfile;
	final begin
		if ($value$plusargs("sig=%s", sigfile)) begin
			fd = $fopen(sigfile, "w");
			for (w = 0; w < SIG_WORDS; w = w + 1) begin
		`ifdef SIG_FROM_MEM
				v = {soc.DataMem.memory[(SIG_BASE-32'h8000_0000)+w*4+3], soc.DataMem.memory[(SIG_BASE-32'h8000_0000)+w*4+2],
					soc.DataMem.memory[(SIG_BASE-32'h8000_0000)+w*4+1], soc.DataMem.memory[(SIG_BASE-32'h8000_0000)+w*4]};
		`else
				v = {sig_mem[w*4+3], sig_mem[w*4+2], sig_mem[w*4+1], sig_mem[w*4]};
		`endif
				$fdisplay(fd, "%08x", v);
			end
			$fclose(fd);
		end
	end
endmodule
