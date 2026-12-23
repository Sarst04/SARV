////////////////////////////////////////////////////////////////////////////////
// File       : sarv_rvfi.vh
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-23
// Description:
//   RVFI trace logic added to the copy of SARV_Core.
//
// Revisions:
//   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////
// RVFI trace logic for SARV_Core (NRET = 1).
//
// Included just before `endmodule` of SARV_Core by prepare.py. It only observes
// the core: nothing here drives a functional signal.
//
//   D, E  : shadow the raw (possibly compressed) instruction word.
//   E exit: operands, next PC, trap, privilege and CSR read values are captured.
//   M exit: the data bus transaction is captured.
//   W     : the instruction retires (rvfi_valid).
//
// The shadow registers use the same stall/clear controls as the pipeline.
////////////////////////////////////////////////////////////////////////////////
`ifdef RISCV_FORMAL
	reg [31:0] rvf_insn_D, rvf_insn_E;

	always @(posedge clk, posedge rst) begin
		if (rst)			rvf_insn_D <= 0;
		else if (clear_D)	rvf_insn_D <= 0;
		else if (!stall_D)	rvf_insn_D <= rvf_insn_F;
	end
	always @(posedge clk, posedge rst) begin
		if (rst)			rvf_insn_E <= 0;
		else if (clear_EC)	rvf_insn_E <= 0;
		else if (!stall_EC)	rvf_insn_E <= rvf_insn_D;
	end

`ifdef SARV_FAIRNESS
	// Instructions that stall by design are excluded from the liveness check. It
	// has to happen in E: they can stall the pipeline before they ever retire.
	//   PAUSE and any FENCE with bit 24 set: 256 cycles, far beyond the bound.
	//   WFI (also its reserved forms with rd/rs1 != 0): sleeps until an interrupt.
	//   mcpictrl: enables CPI throttling.
	always @* if (!rst) begin
		assume (!pause_E_i);
		if (stageSignalValid_E_i && instOpcode_C_i == 7'h73) begin
			assume (!(funct3_E_i == 3'b000 && rvf_insn_E[31:20] == 12'h105));
			assume (!(funct3_E_i != 3'b000 && rvf_insn_E[31:20] == 12'h7C4));
		end
	end
`endif

	// ------------------------------------------------------------ E stage
	wire rvf_fire_E = stageSignalValid_E_i & ~stall_EC;
	wire rvf_trap_E = illegalInstruction_C_o | rvf_ecall | rvf_ebreak;

	// Source registers actually read by this instruction
	wire [6:0] rvf_op = instOpcode_C_i;
	wire rvf_uses_rs1 = (rvf_op == 7'h03) | (rvf_op == 7'h23) | (rvf_op == 7'h63) | (rvf_op == 7'h67) |
						(rvf_op == 7'h13) | (rvf_op == 7'h33) | (rvf_op == 7'h2F) |
						(rvf_op == 7'h73 & funct3_E_i != 3'b000 & ~funct3_E_i[2]);
	wire rvf_uses_rs2 = (rvf_op == 7'h23) | (rvf_op == 7'h63) | (rvf_op == 7'h33) | (rvf_op == 7'h2F);

	wire [31:0] rvf_pc_next = changePCSrc_C_o_A_i						? PCTarget_C_o_A_i :
							  (jump_E_i | branchTakenDetect_E_o_A_i)	? PCTarget_E_o_A_i :
																		  nextPC_E_i;

	// First instruction after an interrupt was taken
	reg rvf_intr_pending;
	always @(posedge clk, posedge rst) begin
		if (rst)						rvf_intr_pending <= 0;
		else if (rvf_raiseInterrupt)	rvf_intr_pending <= 1;
		else if (rvf_fire_E)			rvf_intr_pending <= 0;
	end

	// ------------------------------------------------------------ M stage
	reg			m_fresh;	// first cycle of an instruction in M: CSR writes are now visible
	reg			m_trap, m_intr;
	reg [31:0]	m_insn, m_pc, m_pc_next, m_rs1_data, m_rs2_data;
	reg [ 4:0]	m_rs1_addr, m_rs2_addr;
	reg [ 1:0]	m_mode;

	always @(posedge clk, posedge rst) begin
		if (rst)	m_fresh <= 0;
		else		m_fresh <= ~stall_MX & ~clear_MX;
	end
	always @(posedge clk, posedge rst) begin
		if (rst) begin
			{m_trap, m_intr, m_insn, m_pc, m_pc_next, m_rs1_data, m_rs2_data, m_rs1_addr, m_rs2_addr, m_mode} <= 0;
		end else if (clear_MX) begin
			{m_trap, m_intr, m_insn, m_pc, m_pc_next, m_rs1_data, m_rs2_data, m_rs1_addr, m_rs2_addr, m_mode} <= 0;
		end else if (!stall_MX) begin
			m_trap		<= rvf_trap_E;
			m_intr		<= rvf_intr_pending;
			m_insn		<= (rvf_insn_E[1:0] == 2'b11) ? rvf_insn_E : {16'b0, rvf_insn_E[15:0]};
			m_pc		<= PC_E_i;
			m_pc_next	<= rvf_pc_next;
			m_rs1_addr	<= rvf_uses_rs1 ? rs1Addr_E_i : 5'd0;
			m_rs2_addr	<= rvf_uses_rs2 ? rs2Addr_E_i : 5'd0;
			m_rs1_data	<= rvf_uses_rs1 ? rs1Data_E_i : 32'd0;
			m_rs2_data	<= rvf_uses_rs2 ? rs2Data_E_i : 32'd0;
			m_mode		<= rvf_priv;
		end
	end

	wire [3:0] rvf_size_mask = (memoryAccessType == 2'b00) ? 4'b0001 :
							   (memoryAccessType == 2'b01) ? 4'b0011 :
							   (memoryAccessType == 2'b10) ? 4'b1111 : 4'b0000;

	// ------------------------------------------------------------ W stage
	reg			w_trap, w_intr;
	reg [31:0]	w_insn, w_pc, w_pc_next, w_rs1_data, w_rs2_data;
	reg [ 4:0]	w_rs1_addr, w_rs2_addr;
	reg [ 1:0]	w_mode;
	reg [31:0]	w_mem_addr, w_mem_rdata, w_mem_wdata;
	reg [ 3:0]	w_mem_rmask, w_mem_wmask;
	reg [63:0]	rvf_order;

	always @(posedge clk, posedge rst) begin
		if (rst) begin
			{w_trap, w_intr, w_insn, w_pc, w_pc_next, w_rs1_data, w_rs2_data, w_rs1_addr, w_rs2_addr, w_mode} <= 0;
			{w_mem_addr, w_mem_rdata, w_mem_wdata, w_mem_rmask, w_mem_wmask} <= 0;
		end else if (!stall_W) begin
			{w_trap, w_intr, w_insn, w_pc, w_pc_next, w_rs1_data, w_rs2_data, w_rs1_addr, w_rs2_addr, w_mode} <=
			{m_trap, m_intr, m_insn, m_pc, m_pc_next, m_rs1_data, m_rs2_data, m_rs1_addr, m_rs2_addr, m_mode};
			w_mem_addr	<= memoryAddress;
			w_mem_rmask	<= memoryReadRequest  ? rvf_size_mask : 4'b0;
			w_mem_wmask	<= memoryWriteRequest ? rvf_size_mask : 4'b0;
			w_mem_rdata	<= memoryReadData;
			w_mem_wdata	<= memoryWriteData;
		end
	end

	assign rvfi_valid = ~rst & stageSignalValid_W_i & ~stall_W;

	always @(posedge clk, posedge rst) begin
		if (rst)				rvf_order <= 0;
		else if (rvfi_valid)	rvf_order <= rvf_order + 1;
	end

	wire [4:0] rvf_rd = (regWrite_W_i & ~w_trap) ? rd_W_i : 5'd0;

	assign rvfi_order		= rvf_order;
	assign rvfi_insn		= w_insn;
	assign rvfi_trap		= w_trap;
	assign rvfi_halt		= 1'b0;
	assign rvfi_intr		= w_intr;
	assign rvfi_mode		= w_mode;
	assign rvfi_ixl			= 2'd1;
	assign rvfi_rs1_addr	= w_rs1_addr;
	assign rvfi_rs2_addr	= w_rs2_addr;
	assign rvfi_rs1_rdata	= w_rs1_data;
	assign rvfi_rs2_rdata	= w_rs2_data;
	assign rvfi_rd_addr		= rvf_rd;
	assign rvfi_rd_wdata	= (rvf_rd == 5'd0) ? 32'd0 : writeBackResult_W_i;
	assign rvfi_pc_rdata	= w_pc;
	assign rvfi_pc_wdata	= w_pc_next;
	assign rvfi_mem_addr	= w_mem_addr;
	assign rvfi_mem_rmask	= w_mem_rmask;
	assign rvfi_mem_wmask	= w_mem_wmask;
	assign rvfi_mem_rdata	= w_mem_rdata;
	assign rvfi_mem_wdata	= w_mem_wdata;

	// ------------------------------------------------------------ CSR channels
	// rdata: value when the instruction is in E. wdata: value one cycle later.
	`define SARV_CSR_TRACE(NAME, W, WMASK)											\
		reg [W-1:0] m_``NAME``_rdata, m_``NAME``_wmask, m_``NAME``_wdata;			\
		reg [W-1:0] w_``NAME``_rdata, w_``NAME``_wmask, w_``NAME``_wdata;			\
		always @(posedge clk, posedge rst) begin									\
			if (rst)				{m_``NAME``_rdata, m_``NAME``_wmask} <= 0;		\
			else if (clear_MX)		{m_``NAME``_rdata, m_``NAME``_wmask} <= 0;		\
			else if (!stall_MX) begin												\
				m_``NAME``_rdata <= rvf_``NAME;										\
				m_``NAME``_wmask <= rvf_fire_E ? (WMASK) : {W{1'b0}};				\
			end																		\
		end																			\
		always @(posedge clk) if (m_fresh) m_``NAME``_wdata <= rvf_``NAME;			\
		always @(posedge clk) if (!stall_W) begin									\
			w_``NAME``_rdata <= m_``NAME``_rdata;									\
			w_``NAME``_wmask <= m_``NAME``_wmask;									\
			w_``NAME``_wdata <= m_fresh ? rvf_``NAME : m_``NAME``_wdata;			\
		end																			\
		assign rvfi_csr_``NAME``_rmask = {W{1'b1}};									\
		assign rvfi_csr_``NAME``_rdata = w_``NAME``_rdata;							\
		assign rvfi_csr_``NAME``_wmask = w_``NAME``_wmask;							\
		assign rvfi_csr_``NAME``_wdata = w_``NAME``_wdata;

	`ifdef RISCV_FORMAL_CSR_MSTATUS
		`SARV_CSR_TRACE(mstatus,  32, {32{rvf_mstatus_we}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MTVEC
		`SARV_CSR_TRACE(mtvec,    32, {32{rvf_mtvec_we}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MSCRATCH
		`SARV_CSR_TRACE(mscratch, 32, {32{rvf_mscratch_we}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MEPC
		`SARV_CSR_TRACE(mepc,     32, {32{rvf_mepc_we}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MCAUSE
		`SARV_CSR_TRACE(mcause,   32, {32{rvf_mcause_we}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MTVAL
		`SARV_CSR_TRACE(mtval,    32, {32{rvf_mtval_we}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MCYCLE
		`SARV_CSR_TRACE(mcycle,   64, {{32{rvf_mcycle_we[1]}},   {32{rvf_mcycle_we[0]}}})
	`endif
	`ifdef RISCV_FORMAL_CSR_MINSTRET
		`SARV_CSR_TRACE(minstret, 64, {{32{rvf_minstret_we[1]}}, {32{rvf_minstret_we[0]}}})
	`endif
`endif
