////////////////////////////////////////////////////////////////////////////////
// File       : wrapper.sv
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   riscv-formal wrapper: free instruction/data memories and interrupts
//   plus the per-check assumptions.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// riscv-formal wrapper: SARV_Core with unconstrained memories and interrupts.
//
// The only assumptions are the bus contract that hw/models/SOC.v implements,
// plus the per-check restrictions selected by the SARV_* defines in checks.cfg.
`ifdef SARV_IMEM_CHECK
`include "rvfi_imem_check.sv"
`endif
`ifdef SARV_DMEM_CHECK
`include "rvfi_dmem_check.sv"
`endif

module rvfi_wrapper (
	input clock,
	input reset,
	`RVFI_OUTPUTS
);
	(* keep *) `rvformal_rand_reg [31:0] imem_data;
	(* keep *) `rvformal_rand_reg		 imem_wait;
	(* keep *) `rvformal_rand_reg [31:0] dmem_rdata;
	(* keep *) `rvformal_rand_reg		 dmem_wait;
	(* keep *) `rvformal_rand_reg		 mei, sei, mti, msi;
	(* keep *) `rvformal_rand_reg [31:0] mtime, mtimeh;

	(* keep *) wire [31:0] imem_addr, dmem_addr, dmem_wdata;
	(* keep *) wire		   imem_read, dmem_read, dmem_write, atomic;
	(* keep *) wire [ 1:0] dmem_type;
	(* keep *) wire [ 4:0] atomic_op;

	// SOC.v: a fetch from a half-word address needs two accesses
	wire imem_unaligned = imem_read & imem_addr[1];

	// A memory only stalls an access that is being made
	wire imem_stall = imem_wait & imem_read;
	wire dmem_stall = dmem_wait & (dmem_read | dmem_write | atomic);

	SARV_Core #(
		.ENABLE_CARRY_LESS_MULTIPLIER(1)
	) uut (
		.clk							(clock),
		.rst							(reset),
		.MEI							(mei),
		.SEI							(sei),
		.MTI							(mti),
		.MSI							(msi),
		.instructionMemoryAddress		(imem_addr),
		.instructionMemoryReadRequest	(imem_read),
		.instructionMemoryData			(imem_data),
		.instructionMemoryWaitRequest	(imem_stall),
		.instructionMemoryUnalignedAccess(imem_unaligned),
		.memoryAddress					(dmem_addr),
		.memoryWriteData				(dmem_wdata),
		.memoryReadData					(dmem_rdata),
		.memoryAccessType				(dmem_type),
		.memoryWriteRequest				(dmem_write),
		.memoryReadRequest				(dmem_read),
		.memoryWaitRequest				(dmem_stall),
		.mtimeData						(mtime),
		.mtimehData						(mtimeh),
		.atomic							(atomic),
		.atomicOpcode					(atomic_op),
		`RVFI_CONN
	);

	// SYSTEM instructions with funct3=0 (ecall, ebreak, mret, ...) are reserved
	// unless rd = x0. SARV does not reject those encodings and writes rd (see
	// README.md), so they are excluded to let the checks look further.
	always @* if (rvfi_valid && rvfi_insn[6:0] == 7'h73 && rvfi_insn[14:12] == 0)
		assume (rvfi_insn[11:7] == 0);

	wire csr_access = rvfi_insn[6:0] == 7'h73 && rvfi_insn[14:12] != 0;

`ifdef SARV_CSRC
	// The csrc checks do not look at rvfi_trap: a CSR instruction that trapped
	// (and wrote nothing) would count as a write. riscv-formal also uses address
	// 0xFFF to mean "no alias", so it takes 0xFFF for the register under test.
	always @* if (rvfi_valid)
		assume (!(csr_access && (rvfi_trap || rvfi_insn[31:20] == 12'hFFF)));
`endif

`ifdef SARV_CSRW
	// SARV has no mcounteren: user counters trap below M-mode (as if it were 0).
	always @* if (rvfi_valid && rvfi_mode != 3)
		assume (!(csr_access && (rvfi_insn[31:25] == 7'h60 || rvfi_insn[31:25] == 7'h64)));
`endif

`ifdef SARV_STABLE_IMEM
	// No self-modifying code: every half-word address always reads the same value
	// within the bounded trace.
	localparam LOG = 32;
	reg [LOG-1:0] log_valid = 0;
	reg [31:0]	  log_addr [0:LOG-1];
	reg [15:0]	  log_data [0:LOG-1];
	wire		  fetch_lo = !reset && imem_read && !imem_stall;
	wire		  fetch_hi = fetch_lo && !imem_unaligned;
	integer k;
	always @* for (k = 0; k < LOG; k = k + 1) if (log_valid[k]) begin
		if (fetch_lo && log_addr[k] == imem_addr)	  assume (log_data[k] == imem_data[15:0]);
		if (fetch_hi && log_addr[k] == imem_addr + 2) assume (log_data[k] == imem_data[31:16]);
	end
	always @(posedge clock) begin
		for (k = LOG-1; k >= 2; k = k - 1) begin
			log_valid[k] <= log_valid[k-2];
			log_addr[k]  <= log_addr[k-2];
			log_data[k]  <= log_data[k-2];
		end
		log_valid[0] <= fetch_lo;
		log_addr[0]  <= imem_addr;
		log_data[0]  <= imem_data[15:0];
		log_valid[1] <= fetch_hi;
		log_addr[1]  <= imem_addr + 2;
		log_data[1]  <= imem_data[31:16];
	end
`endif

`ifdef SARV_FAIRNESS
	// Liveness: bounded memory latency (no WFI, CPI throttling or FENCE/PAUSE
	// stall: see rvfi/sarv_rvfi.vh).
	// As in hw/models/Memory, once the data memory has acknowledged a request it
	// stays ready while the core keeps presenting that same request. Without
	// this, an adversarial memory can restart its latency on every cycle the
	// fetch unit is ready, and the two stalls alternate forever.
	reg		   dmem_done = 0;
	reg [31:0] dmem_done_addr;
	reg [ 2:0] dmem_done_kind;
	always @(posedge clock) begin
		dmem_done	   <= (dmem_read | dmem_write | atomic) && !dmem_stall;
		dmem_done_addr <= dmem_addr;
		dmem_done_kind <= {atomic, dmem_read, dmem_write};
	end
	always @* if (dmem_done && dmem_done_addr == dmem_addr && dmem_done_kind == {atomic, dmem_read, dmem_write})
		assume (!dmem_stall);

	reg [1:0] imem_waited = 0, dmem_waited = 0;
	always @(posedge clock) begin
		imem_waited <= imem_stall ? imem_waited + 1 : 0;
		dmem_waited <= dmem_stall ? dmem_waited + 1 : 0;
		assume (imem_waited < 2);
		assume (dmem_waited < 2);
	end
`endif

`ifdef SARV_NO_COUNTINHIBIT
	// Counter checks: software never stops the counters.
	always @* if (rvfi_valid)
		assume (!(rvfi_insn[6:0] == 7'h73 && rvfi_insn[14:12] != 0 && rvfi_insn[31:20] == 12'h320));
`endif

`ifdef SARV_IMEM_CHECK
	// Instruction memory: the half-word at check_addr always reads check_data.
	(* keep *) wire [31:0] check_addr;
	(* keep *) wire [15:0] check_data;
	rvfi_imem_check checker_inst (
		.clock		(clock),
		.reset		(reset),
		.enable		(1'b1),
		.imem_addr	(check_addr),
		.imem_data	(check_data),
		`RVFI_CONN
	);
	always @* if (imem_read && !imem_stall) begin
		if (imem_addr == check_addr)
			assume (imem_data[15:0] == check_data);
		if (!imem_unaligned && imem_addr + 2 == check_addr)
			assume (imem_data[31:16] == check_data);
	end
`endif

`ifdef SARV_DMEM_CHECK
	// Data memory: the 4 bytes at check_addr behave like real RAM.
	(* keep *) wire [31:0] check_addr;
	rvfi_dmem_check checker_inst (
		.clock		(clock),
		.reset		(reset),
		.enable		(1'b1),
		.dmem_addr	(check_addr),
		`RVFI_CONN
	);
	// riscv-formal's checker only tracks accesses made at exactly check_addr, so
	// a misaligned store from a neighbouring address would look like corruption.
	always @* if (rvfi_valid && rvfi_mem_wmask != 0 && rvfi_mem_addr != check_addr)
		assume (rvfi_mem_addr - check_addr + 32'd3 > 32'd6);
	(* keep *) `rvformal_rand_reg [31:0] ram_init;
	reg [31:0] ram;
	reg		   ram_ready = 0;
	wire [31:0] ram_now = ram_ready ? ram : ram_init;
	// type 2'b11 (reserved funct3) transfers nothing
	wire [2:0] nbytes = dmem_type == 2'b00 ? 3'd1 : dmem_type == 2'b01 ? 3'd2 : dmem_type == 2'b10 ? 3'd4 : 3'd0;
	reg [31:0] ram_next;
	integer i, j;
	always @* begin
		ram_next = ram_now;
		for (i = 0; i < 4; i = i + 1)
			for (j = 0; j < 4; j = j + 1)
				if (j < nbytes && dmem_addr + j == check_addr + i) begin
					if (dmem_write && !dmem_stall)
						ram_next[8*i +: 8] = dmem_wdata[8*j +: 8];
					if (dmem_read && !dmem_stall)
						assume (dmem_rdata[8*j +: 8] == ram_now[8*i +: 8]);
				end
	end
	always @(posedge clock) begin
		ram_ready <= 1;
		ram <= ram_next;
	end
`endif
endmodule
