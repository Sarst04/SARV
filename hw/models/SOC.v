module SOC(
	input wire  clk,
	input wire  rst,
	input wire	MSI,
	input wire  MEI,
	input wire  SEI
);
	localparam	INSTRUCTION_MEMORY_BASE_ADDR	= 32'h0000_0000;
	localparam	INSTRUCTION_MEMORY_END_ADDR		= INSTRUCTION_MEMORY_BASE_ADDR + 32'd524288;

	localparam	DATA_MEMORY_BASE_ADDR			= 32'h8000_0000;
	localparam	DATA_MEMORY_END_ADDR			= DATA_MEMORY_BASE_ADDR + 32'd262144;

	localparam	CLINT_BASE_ADDR					= 32'hfff4_0000;
	localparam	CLINT_END_ADDR					= CLINT_BASE_ADDR + 32'hBFFF;

	localparam	UART_BASE_ADDR					= 32'h1000_0000;
	localparam	UART_END_ADDR					= UART_BASE_ADDR + 32'h7;

	localparam	INSTRUCTION_MEMORY_ENABLE_DELAY	= 0;
	localparam	INSTRUCTION_MEMORY_MIN_DELAY	= 1;
	localparam	INSTRUCTION_MEMORY_MAX_DELAY	= 4;
	localparam  INSTRUCTION_MEMORY_ALIGN_HANDLE = 0;

	localparam	DATA_MEMORY_ENABLE_DELAY		= 0;
	localparam	DATA_MEMORY_MIN_DELAY			= 1;
	localparam	DATA_MEMORY_MAX_DELAY			= 4;


	wire 		atomic;
	wire [ 4:0] atomicOpcode;

	wire [31:0] instructionMemoryAddress;
	wire [31:0] instructionMemoryData;
	wire 		instructionMemoryWaitRequest;
	wire		instructionMemoryReadRequest;
	wire		instructionMemoryUnalignedAccess;
	wire		instructionMemoryDataWaitRequest;
	wire		dataMemoryWaitRequest;

	wire [ 1:0] MemoryAccessType;
	wire 		MemoryWriteRequest;
	wire		MemoryReadRequest;
	wire [31:0] MemoryAddress;
	wire [31:0] MemoryWriteData;
	wire [31:0] MemoryReadData;
	wire		MemoryWaitRequest;

	wire		MTI;
	wire [31:0] mtimeData;
	wire [31:0] mtimehData;


	wire		uartSelect;
	wire [31:0]	uartReadData;
	wire		dataMemorySelect;
	wire [31:0]	DataMemoryReadData;
	wire		clintSelect;
	wire [31:0]	clintReadData;
	wire		instructionMemorySelect;
	wire [31:0]	instructionMemoryReadData;

	/* verilator lint_off UNSIGNED */
	assign		dataMemorySelect 		= (MemoryAddress >= DATA_MEMORY_BASE_ADDR) &
										  (MemoryAddress <= DATA_MEMORY_END_ADDR);

	assign		clintSelect 			= (MemoryAddress >= CLINT_BASE_ADDR) &
										  (MemoryAddress <= CLINT_END_ADDR);

	assign		instructionMemorySelect	= (MemoryAddress >= INSTRUCTION_MEMORY_BASE_ADDR) &
										  (MemoryAddress <= INSTRUCTION_MEMORY_END_ADDR);


	assign		uartSelect				= (MemoryAddress >= UART_BASE_ADDR) &
										  (MemoryAddress <= UART_END_ADDR);
	/* verilator lint_on UNSIGNED */

	assign		MemoryReadData		= (uartSelect				== 1'b1) ? uartReadData :
									  (dataMemorySelect 		== 1'b1) ? DataMemoryReadData :
									  (clintSelect 				== 1'b1) ? clintReadData :
									  (instructionMemorySelect 	== 1'b1) ? instructionMemoryReadData :
										32'bz;

	SARV_Core Core(
		.clk(clk),
		.rst(rst),

		.MEI(MEI),
		.SEI(SEI),
		.MTI(MTI),
		.MSI(MSI),

		.instructionMemoryAddress(instructionMemoryAddress),
		.instructionMemoryReadRequest(instructionMemoryReadRequest),
		.instructionMemoryData(instructionMemoryData),
		.instructionMemoryWaitRequest(instructionMemoryWaitRequest),
		.instructionMemoryUnalignedAccess(instructionMemoryUnalignedAccess),

		.memoryAddress(MemoryAddress),
		.memoryWriteData(MemoryWriteData),
		.memoryAccessType(MemoryAccessType),
		.memoryWriteRequest(MemoryWriteRequest),
		.memoryReadRequest(MemoryReadRequest),
		.memoryReadData(MemoryReadData),
		.memoryWaitRequest(MemoryWaitRequest),

		.mtimeData(mtimeData),
		.mtimehData(mtimehData),

		.atomic(atomic),
		.atomicOpcode(atomicOpcode)
	);

	assign		MemoryWaitRequest	= (dataMemorySelect 		== 1'b1) ? dataMemoryWaitRequest :
									  (clintSelect 				== 1'b1) ? 1'b0 :
									  (instructionMemorySelect 	== 1'b1) ? instructionMemoryDataWaitRequest :
										1'b0;

	instructionMemoryModel #(
		.MEM_SIZE(INSTRUCTION_MEMORY_END_ADDR - INSTRUCTION_MEMORY_BASE_ADDR),
		.ENABLE_DELAY(INSTRUCTION_MEMORY_ENABLE_DELAY),
		.MIN_LAT(INSTRUCTION_MEMORY_MIN_DELAY),
		.MAX_LAT(INSTRUCTION_MEMORY_MAX_DELAY),
		.INIT_FILE("sim/instruction.hex"),
		.ENABLE_UNALIGNED_ACCESS(INSTRUCTION_MEMORY_ALIGN_HANDLE)
	) instructionMem(
		.clk(clk),
		.rst(rst),

		.readRequestA(instructionMemoryReadRequest),
		.addrA(instructionMemoryAddress - INSTRUCTION_MEMORY_BASE_ADDR),
		.dataOutA(instructionMemoryData),
		.accessTypeA(2'b10),
		.waitRequestA(instructionMemoryWaitRequest),
		.unalignedAccessA(instructionMemoryUnalignedAccess),

		.readRequestB(MemoryReadRequest),
		.chipSelectB(instructionMemorySelect),
		.addrB(MemoryAddress - INSTRUCTION_MEMORY_BASE_ADDR),
		.dataOutB(instructionMemoryReadData),
		.accessTypeB(MemoryAccessType),
		.waitRequestB(instructionMemoryDataWaitRequest)
	);

	dataMemoryModel #(
		.MEM_SIZE(DATA_MEMORY_END_ADDR - DATA_MEMORY_BASE_ADDR),
		.ENABLE_DELAY(DATA_MEMORY_ENABLE_DELAY),
		.MIN_LAT(DATA_MEMORY_MIN_DELAY),
		.MAX_LAT(DATA_MEMORY_MAX_DELAY)
	) DataMem(
		.clk(clk),
		.rst(rst),

		.readRequest(MemoryReadRequest),
		.writeRequest(MemoryWriteRequest),
		.chipSelect(dataMemorySelect),

		.accessType(MemoryAccessType),
		.address(MemoryAddress - DATA_MEMORY_BASE_ADDR),
		.dataIn(MemoryWriteData),
		.dataOut(DataMemoryReadData),
		.waitRequest(dataMemoryWaitRequest)
	);

	uartModel UART(
		.clk(clk),
		.rst(rst),
		.readRequest(MemoryReadRequest),
		.writeRequest(MemoryWriteRequest),
		.chipSelect(uartSelect),
		.stall(Core.stall_MX),
		.address(MemoryAddress - UART_BASE_ADDR),
		.dataIn(MemoryWriteData),
		.dataOut(uartReadData)
	);

	clint CLINT(
		.clk(clk),
		.rst(rst),
		.readRequest(MemoryReadRequest),
		.writeRequest(MemoryWriteRequest),
		.chipSelect(clintSelect),
		.MTI(MTI),
		.address(MemoryAddress - CLINT_BASE_ADDR),
		.dataIn(MemoryWriteData),
		.dataOut(clintReadData),
		.mtimeData(mtimeData),
		.mtimehData(mtimehData)
	);

endmodule
