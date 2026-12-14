`timescale 1ns/1ps
module tb_nco;
    `include "vectors/nco_ftw.vh"
    localparam NS = 4096, LAT = 15;
    reg clk = 0, rst = 1;
    wire signed [17:0] c, s;
    reg [39:0] vout [0:NS-1];
    integer i, err = 0;
    nco #(.PW(32), .W(16), .ITER(14)) dut(.clk(clk), .rst(rst), .ftw(FTW), .cos_o(c), .sin_o(s));
    always #5 clk = ~clk;
    initial begin
        $readmemh("vectors/nco_out.hex", vout);
        @(posedge clk); #1 rst = 0;
        for (i = 0; i < NS + LAT; i = i + 1) begin
            @(posedge clk); #1;
            if (i >= LAT - 1 && i - (LAT - 1) < NS)
                if ({c, s} !== {vout[i-LAT+1][37:20], vout[i-LAT+1][17:0]}) begin
                    if (err < 5) $display("mismatch n=%0d got %h %h exp %h", i-LAT+1, c, s, vout[i-LAT+1]);
                    err = err + 1;
                end
        end
        if (err == 0) $display("PASS nco: %0d/%0d samples bit-exact", NS, NS);
        else $display("FAIL nco: %0d mismatches", err);
        $finish;
    end
endmodule
