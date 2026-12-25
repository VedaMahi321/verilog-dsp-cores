`timescale 1ns/1ps
module tb_cic;
    localparam NS = 4096, R = 8, NO = NS / R, B = 25;
    reg clk = 0, rst = 1, en = 0;
    reg  signed [15:0] x;
    wire signed [B-1:0] y;
    wire valid;
    reg [15:0] xv [0:NS-1];
    reg [B-1:0] yv [0:NO-1];
    integer i, o = 0, err = 0;
    cic_dec #(.W(16), .N(3), .R(R)) dut(.clk(clk), .rst(rst), .en(en), .x(x), .y(y), .valid(valid));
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
        $readmemh("vectors/cic_x.hex", xv); $readmemh("vectors/cic_y.hex", yv);
        @(posedge clk); @(posedge clk); rst = 0; en = 1;
        for (i = 0; i < NS; i = i + 1) begin x = xv[i]; @(posedge clk); #2; end
        x = 0; repeat (2*R) @(posedge clk);
        if (err == 0 && o == NO) $display("PASS cic_dec: %0d/%0d outputs bit-exact", o, NO);
        else $display("FAIL cic_dec: %0d mismatches, %0d outputs", err, o);
        $finish;
    end
endmodule
