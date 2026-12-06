////////////////////////////////////////////////////////////////////////////////
// File      : popCount.v
// Author(s) : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Date      : 2026-12-05 (last modified)
// Description:
//	Balanced population count tree for B extension
////////////////////////////////////////////////////////////////////////////////
module popCount (
    input  wire [31:0] in,
    output wire [31:0] count
);

    wire [1:0] sum2  [0:15];
    wire [2:0] sum4  [0:7];
    wire [3:0] sum8  [0:3];
    wire [4:0] sum16 [0:1];
    wire [5:0] sum32;

    genvar i;
    generate
        for (i = 0; i < 16; i = i + 1) begin : GEN_SUM2
            assign sum2[i] = {1'b0, in[2*i]} + {1'b0, in[2*i+1]};
        end

        for (i = 0; i < 8; i = i + 1) begin : GEN_SUM4
            assign sum4[i] = {1'b0, sum2[2*i]} + {1'b0, sum2[2*i+1]};
        end

        for (i = 0; i < 4; i = i + 1) begin : GEN_SUM8
            assign sum8[i] = {1'b0, sum4[2*i]} + {1'b0, sum4[2*i+1]};
        end

        for (i = 0; i < 2; i = i + 1) begin : GEN_SUM16
            assign sum16[i] = {1'b0, sum8[2*i]} + {1'b0, sum8[2*i+1]};
        end
    endgenerate

    assign sum32 = {1'b0, sum16[0]} + {1'b0, sum16[1]};

    assign count = {26'b0, sum32};

endmodule
