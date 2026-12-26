`timescale 1ns/1ps
module tb_hb;
    `include "vectors/hb_coeffs.vh"
    localparam NS = 4096, NO = NS / 2;
    reg clk = 0, rst = 1, en = 0;
    reg  signed [15:0] x;
    wire signed [15:0] y;
    wire valid;
    reg [15:0] xv [0:NS-1];
    reg [15:0] yv [0:NO-1];
    integer i, o = 0, err = 0;
    hb_dec #(.W(16), .CW(18), .K(6), .HC(HB_COEFFS)) dut(.clk(clk), .rst(rst), .en(en), .x(x), .y(y), .valid(valid));
    always #5 clk = ~clk;
    always @(posedge clk) begin
        #1;
        if (valid && o < NO) begin
            if (y !== yv[o]) begin
                if (err < 5) $display("mismatch out=%0d got %h exp %h", o, y, yv[o]);
                err = err + 1;
            end
            o = o + 1;
        end
    end
    initial begin
        $readmemh("vectors/hb_x.hex", xv); $readmemh("vectors/hb_y.hex", yv);
        @(posedge clk); @(posedge clk); rst = 0; en = 1;
        for (i = 0; i < NS; i = i + 1) begin x = xv[i]; @(posedge clk); #2; end
        en = 0; repeat (8) @(posedge clk);
        if (err == 0 && o == NO) $display("PASS hb_dec: %0d/%0d outputs bit-exact", o, NO);
        else $display("FAIL hb_dec: %0d mismatches, %0d outputs", err, o);
        $finish;
    end
endmodule
