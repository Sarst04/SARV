////////////////////////////////////////////////////////////////////////////////
// File      : FetchStage.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-06-22 (last modified)
// Description:
//   
////////////////////////////////////////////////////////////////////////////////
module fetch_stage (
    input wire 			clk,
    input wire 			rst,
	
	// Control signal
	input  wire		   	stall_F_i,
	input  wire			instMemWaitRequest_F_i,
	input  wire			disablePCAdder_F_i,
	input  wire			disableInstLoad_F_i,
	input  wire			predictTaken_F_i,
	input  wire			unAlignFetch_F_i,
	
	output wire			instCountEn_F_o,
	output wire			instMemWaitRequest_F_o,
	output wire			stageSignalValid_F_o,
	output wire			instructionMemoryReadRequest_F_o,
	output wire			predictTaken_F_o,
	output wire			returnDetected_F_o,

	// Data signal
	input  wire [31:0]	PC_F_i,
	input  wire [31:0] 	instructionMemoryData_F_i,

	output wire [31:0] 	instruction_F_o,
	output wire [31:0]  instructionMemoryAddress_F_o,
	output wire [31:0] 	PC_F_o,
	output wire [31:0] 	nextPC_F_o
);
	wire [31:0] 	instructionMemoryData;

	assign	instCountEn_F_o			=	~stall_F_i;
	assign	stageSignalValid_F_o	=	~stall_F_i;
	assign  predictTaken_F_o		=	predictTaken_F_i;

	assign	PC_F_o					=	PC_F_i;
	
	wire		compressedFlag;  
	wire [31:0] decompressInstruction;

	assign instruction_F_o 		= (compressedFlag == 0)	? instructionMemoryData	: decompressInstruction;

 	return_detector ReturnDetector(
		.instruction(instruction_F_o),

		.returnDetected(returnDetected_F_o)
	);

	
	instruction_load_unit InstructionLoadUnit(
		.clk(clk),
		.rst(rst),
		.waitRequest_F_i(instMemWaitRequest_F_i),
		.disableInstLoad_F_i(disableInstLoad_F_i),
		.unAlignFetch_F_i(unAlignFetch_F_i),

		.waitRequest_F_o(instMemWaitRequest_F_o),

		.PC_F_i(PC_F_i),
		.instructionMemoryData_F_i(instructionMemoryData_F_i),

		.instructionMemoryAddress_F_o(instructionMemoryAddress_F_o),
		.instructionMemoryData(instructionMemoryData),
		.instructionMemoryReadRequest_F_o(instructionMemoryReadRequest_F_o)
	);

	decompress_controller DecompressController(
		.instruction_F_i(instructionMemoryData),

		.compressedFlag(compressedFlag)
	);
	
 	decompress_unit DecompressUnit(
		.compressedInst(instructionMemoryData[15:0]),
		.decompressInst(decompressInstruction)
	);

	wire [31:0] PCPlus2;
	wire [31:0] PCPlus4;

	adder pcAddCompressed (
		.inA(PC_F_i),
		.inB(32'd2),
		.out(PCPlus2)
	);

	adder pcAddNormal (
		.inA(PC_F_i),
		.inB(32'd4),
		.out(PCPlus4)
	);

	assign nextPC_F_o	=	(disablePCAdder_F_i == 1'b1) ? PC_F_i :
							(compressedFlag == 1'b0)	? PCPlus4 : PCPlus2;
endmodule
