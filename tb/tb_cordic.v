`timescale 1ns/1ps
module tb_cordic;
    localparam NV = 3000, LAT = 15;
    reg clk = 0;
    reg  signed [15:0] xi, yi, zi;
    wire signed [17:0] xo, yo;
    reg [47:0] vin [0:NV-1];
    reg [39:0] vout [0:NV-1];
    integer i, err = 0;
    cordic_rot #(.W(16), .AW(16), .ITER(14)) dut(.clk(clk), .xi(xi), .yi(yi), .zi(zi), .xo(xo), .yo(yo));
    always #5 clk = ~clk;
    initial begin
        $readmemh("vectors/cordic_in.hex", vin); $readmemh("vectors/cordic_out.hex", vout);
        for (i = 0; i < NV + LAT; i = i + 1) begin
            if (i < NV) {xi, yi, zi} = vin[i];
            @(posedge clk); #1;
            if (i >= LAT - 1 && i - (LAT - 1) < NV) begin
                if ({xo, yo} !== {vout[i-LAT+1][37:20], vout[i-LAT+1][17:0]}) begin
                    if (err < 5) $display("mismatch v=%0d got %h %h", i-LAT+1, xo, yo);
                    err = err + 1;
                end
            end
        end
        if (err == 0) $display("PASS cordic_rot: %0d/%0d vectors bit-exact", NV, NV);
        else $display("FAIL cordic_rot: %0d mismatches", err);
        $finish;
    end
endmodule
