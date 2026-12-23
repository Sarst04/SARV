////////////////////////////////////////////////////////////////////////////////
// File      : CSRController.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-05-19 (last modified)
// Description:
//   
////////////////////////////////////////////////////////////////////////////////
module CSR_controller(
	// Control signal
	input  wire [ 2:0] 	funct3,
	input  wire 		systemInst,
	
	output reg  [ 1:0]	operation,
	output reg			PassCSRData,
	output reg 			PassCSRAddr,
	output reg			CSRDataSelect,
	output reg 			ecall,
	output reg			ebreak,
	output reg			sret,
	output reg			mret,
	output reg			wfi,
	output reg			changeExeSrc,
	output reg			CSRAccess,
	output reg			illegalCSRAccess,

	// Data signal
	input  wire [11:0]	funct12,
	input  wire [ 1:0]  curPriv,
	input  wire 		csrExists,
	input  wire 		tw,         // mstatus.TW:  WFI in S-mode is illegal
	input  wire 		tsr,        // mstatus.TSR: SRET in S-mode is illegal
	input  wire [ 4:0]  rs1Addr
);

    localparam PRIV_U 			= 2'b00;
    localparam PRIV_S 			= 2'b01;
    localparam PRIV_M 			= 2'b11;

	// CSR Instructions
	localparam SystemInstr		= 	3'b000;
	localparam CSRRW 			= 	3'b001;
	localparam CSRRS 			= 	3'b010;
	localparam CSRRC 			= 	3'b011;

	localparam CSRRWI 			= 	3'b101;
	localparam CSRRSI 			= 	3'b110;
	localparam CSRRCI 			= 	3'b111;

	// X0 register
	localparam REG_X0			=	5'b00000;

	// operation
	localparam 	Write 			=	2'b01;
	localparam 	Set	 			=	2'b10;
	localparam 	Clear	 		=	2'b11;

	// CSR Data Select
	localparam 	RS1 			=	1'b0;
	localparam 	uimm	 		=	1'b1;

	// System Instructions
	localparam 	ECALL 			=	12'h0;
	localparam 	EBREAK 			=	12'h1;
	localparam 	SRET	 		=	12'h102;
	localparam 	MRET	 		=	12'h302;
	localparam 	WFI		 		=	12'h105;
	
	
    wire [11:0] csrAddr;
    assign 		csrAddr 			= funct12;

    wire [1:0] 	csrPrivilege;
    assign 		csrPrivilege 		= csrAddr[9:8];
	
	wire 		csrPrivilegeAllowed;
    
    wire        csrIsUserCounter    = (csrAddr[11:5] == 7'h60) | (csrAddr[11:5] == 7'h64);
    assign 		csrPrivilegeAllowed = (csrPrivilege <= curPriv) & ~(csrIsUserCounter & (curPriv != PRIV_M));

    wire 		csrReadOnly;
    assign 		csrReadOnly 		= (csrAddr[11:10] == 2'b11);

    reg csrWriteIntent;
    always @(*) begin
        csrWriteIntent = 1'b0;
        case (funct3)
            CSRRW:
                csrWriteIntent = 1'b1;
            CSRRS:
                csrWriteIntent = (rs1Addr != REG_X0);
            CSRRC:
                csrWriteIntent = (rs1Addr != REG_X0);
            CSRRWI:
                csrWriteIntent = 1'b1;
            CSRRSI:
                csrWriteIntent = (rs1Addr != REG_X0);
            CSRRCI:
                csrWriteIntent = (rs1Addr != REG_X0);
            default: ;
        endcase
    end

    wire   csrWriteAllowed;
    assign csrWriteAllowed 		= !(csrReadOnly & csrWriteIntent);

	always @(*) begin
		{operation, PassCSRData, PassCSRAddr, CSRDataSelect, ecall, mret, sret, wfi, changeExeSrc, CSRAccess, illegalCSRAccess, ebreak} = 
		{2'b0	  , 1'b0	   , 1'b0		, 1'b0		   , 1'b0 , 1'b0, 1'b0,1'b0, 1'b0		 , 1'b0		, 1'b0			  , 1'b0  };
        if (systemInst) begin
            if (funct3 == SystemInstr) begin
                case (funct12)
                    ECALL: begin
                        ecall = 1'b1;
                    end
                    EBREAK: begin
                        ebreak = 1'b1;
                    end
                    SRET: begin
                        if ((curPriv == PRIV_M) || ((curPriv == PRIV_S) && !tsr)) begin
                            sret = 1'b1;
                        end else begin
                            illegalCSRAccess = 1'b1;
                        end
                    end
                    MRET: begin
                        if (curPriv == PRIV_M) begin
                            mret = 1'b1;
                        end else begin
                            illegalCSRAccess = 1'b1;
                        end
                    end
                    WFI: begin
                        if ((curPriv == PRIV_M) || ((curPriv == PRIV_S) && !tw)) begin
                            wfi = 1'b1;
                        end else begin
                            illegalCSRAccess = 1'b1;
                        end
                    end
                    default: begin
                        illegalCSRAccess = 1'b1;
                    end
                endcase
            end else begin
                if (!csrExists | !csrPrivilegeAllowed | !csrWriteAllowed) begin
                    illegalCSRAccess = 1'b1;
                end
                else begin
					PassCSRData			= 1'b1;
					PassCSRAddr			= 1'b1;
					CSRAccess			= 1'b1;
                    case (funct3)
                        CSRRW: begin
                            operation     = Write;
                            CSRDataSelect = RS1;
                            changeExeSrc  = 1'b1;
                        end
                        CSRRS: begin
                            operation     = Set;
                            CSRDataSelect = RS1;
                            changeExeSrc  = 1'b1;
                        end
                        CSRRC: begin
                            operation     = Clear;
                            CSRDataSelect = RS1;
                            changeExeSrc  = 1'b1;
                        end
                        CSRRWI: begin
                            operation     = Write;
                            CSRDataSelect = uimm;
                            changeExeSrc  = 1'b1;
                        end
                        CSRRSI: begin
                            operation     = Set;
                            CSRDataSelect = uimm;
                            changeExeSrc  = 1'b1;
                        end
                        CSRRCI: begin
                            operation     = Clear;
                            CSRDataSelect = uimm;
                            changeExeSrc  = 1'b1;
                        end
                        default: begin
                            illegalCSRAccess = 1'b1;
                        end
                    endcase
                end
            end
        end
    end

endmodule
