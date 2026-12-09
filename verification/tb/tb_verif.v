`timescale 1ns/1ns
////////////////////////////////////////////////////////////////////////////////
// tb_verif.v : verification testbench for SARV (used by verification/Makefile)
//
//  * UART  : a write to 0x1000_0000 prints the low byte as a character.
//  * END   : a write to 0x2000_0000 ends the simulation (same as hw/tb/tb.v).
//  * SIG   : on exit, the words in [sig_begin, sig_end) are written to the file
//            given by +sig=<file> (one 8-digit hex word per line), the same format
//            Spike's +signature option produces.  Defaults: sig_begin=SIG_BASE,
//            sig_end=SIG_BASE+SIG_WORDS*4 (used by the random tests); the RISCOF
//            flow passes +sig_begin=<hex> +sig_end=<hex> taken from the ELF symbols.
//            The data is captured from the core's data bus (no dependence on
//            memory-model internals).  Define SIG_FROM_MEM to read it from
//            soc.DataMem.memory instead.
//  * +timeout=<ticks> : watchdog (default 20,000,000 ticks); prints TB_TIMEOUT.
//
// Keep SIG_BASE/SIG_WORDS in sync with random_test/*.ld and arch_test/sarv/env/link.ld.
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

	// ---- committed data-bus writes (same qualification as hw/tb/tb.v) --------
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

	// ---- signature capture ----------------------------------------------------
	// Shadow copy of the data RAM, built from committed data-bus writes.
	localparam [31:0] RAM_BASE  = 32'h8000_0000;
	localparam        RAM_BYTES = 32'h0002_0000;
	reg [7:0] ram_shadow [0:RAM_BYTES-1];
	integer k;
	initial for (k = 0; k < RAM_BYTES; k = k + 1) ram_shadow[k] = 8'h00;

`ifndef SIG_FROM_MEM
	wire [31:0] off    = soc.MemoryAddress - RAM_BASE;
	wire        in_ram = (soc.MemoryAddress >= RAM_BASE) && (off < RAM_BYTES - 4);
	always @(posedge clk) begin
		if (wr_fire && in_ram) begin
			case (soc.MemoryAccessType)
				2'b00: ram_shadow[off] <= soc.MemoryWriteData[7:0];
				2'b01: begin
					ram_shadow[off]   <= soc.MemoryWriteData[7:0];
					ram_shadow[off+1] <= soc.MemoryWriteData[15:8];
				end
				2'b10: begin
					ram_shadow[off]   <= soc.MemoryWriteData[7:0];
					ram_shadow[off+1] <= soc.MemoryWriteData[15:8];
					ram_shadow[off+2] <= soc.MemoryWriteData[23:16];
					ram_shadow[off+3] <= soc.MemoryWriteData[31:24];
				end
				default: ;
			endcase
		end
	end
`endif

	integer fd;
	reg [31:0] v, a, sbeg, send;
	reg [1023:0] sigfile;
	final begin
		if ($value$plusargs("sig=%s", sigfile)) begin
			sbeg = SIG_BASE;
			if (!$value$plusargs("sig_begin=%h", sbeg)) sbeg = SIG_BASE;
			if (!$value$plusargs("sig_end=%h", send))   send = sbeg + SIG_WORDS*4;
			fd = $fopen(sigfile, "w");
			for (a = sbeg; a < send; a = a + 4) begin
`ifdef SIG_FROM_MEM
				v = {soc.DataMem.memory[a-RAM_BASE+3], soc.DataMem.memory[a-RAM_BASE+2],
				     soc.DataMem.memory[a-RAM_BASE+1], soc.DataMem.memory[a-RAM_BASE]};
`else
				v = {ram_shadow[a-RAM_BASE+3], ram_shadow[a-RAM_BASE+2],
				     ram_shadow[a-RAM_BASE+1], ram_shadow[a-RAM_BASE]};
`endif
				$fdisplay(fd, "%08x", v);
			end
			$fclose(fd);
		end
	end
endmodule
