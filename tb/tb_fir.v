`timescale 1ns/1ps
module tb_fir;
    `include "vectors/fir_coeffs.vh"
    localparam NS = 2000;
    reg clk = 0, rst = 1, en = 0;
    reg  signed [15:0] x;
    wire signed [15:0] y;
    reg [15:0] xv [0:NS-1], yv [0:NS-1];
    integer i, err = 0;
    fir_tdf #(.W(16), .CW(16), .N(8), .COEFFS(COEFFS)) dut(.clk(clk), .rst(rst), .en(en), .x(x), .y(y));
    always #5 clk = ~clk;
    initial begin
        $readmemh("vectors/fir_x.hex", xv); $readmemh("vectors/fir_y.hex", yv);
        @(posedge clk); @(posedge clk); rst = 0; en = 1;
        for (i = 0; i < NS; i = i + 1) begin
            x = xv[i]; @(posedge clk); #1;
            if (y !== yv[i]) begin
                if (err < 5) $display("mismatch n=%0d got %h exp %h", i, y, yv[i]);
                err = err + 1;
            end
        end
        if (err == 0) $display("PASS fir_tdf: %0d/%0d samples bit-exact", NS, NS);
        else $display("FAIL fir_tdf: %0d mismatches", err);
        $finish;
    end
endmodule
