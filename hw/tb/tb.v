`timescale 1ns/1ps
module tb;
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
        forever begin
            #0.59 clk = ~clk;
        end
    end

    initial begin
        	rst = 1;
			MEI = 0;
	 		MSI = 0;
			SEI = 0;
        #20 rst = 0;
		#900_000_000;
        $finish;
    end
	always @(posedge clk) begin
		if (soc.instructionMem.dataOutA === 32'bx) begin
			$display("x data");
			$stop;
		end
	end
	`define UART_ADDR 32'h1000_0000
	always @(posedge clk) begin
		if (soc.MemoryWriteRequest && !soc.Core.stall_MX && soc.MemoryAddress == `UART_ADDR) begin
            $write("%c",soc.MemoryWriteData); 
		end
	end
	`define SIMEND_ADDR 32'h2000_0000
	always @(posedge clk) begin
		if (soc.MemoryWriteRequest && !soc.Core.stall_MX && soc.MemoryAddress == `SIMEND_ADDR) begin
            $write("\n Simulation Ended by Writing in End Address at %0t\n", $time);
        	$finish;
		end
	end
		
endmodule
