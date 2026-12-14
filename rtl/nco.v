// Numerically controlled oscillator: phase accumulator + CORDIC.
// f_out = FTW / 2^PW * f_clk.  The CORDIC input amplitude is chosen as
// round((2^(W-1)-1) / K) so the output peak is about 32767 (output is W+2 bits wide).
module nco #(parameter PW = 32, W = 16, ITER = 14)(
    input  wire          clk, rst,
    input  wire [PW-1:0] ftw,
    output wire signed [W+1:0] cos_o, sin_o
);
    reg [PW-1:0] phase;
    always @(posedge clk) phase <= rst ? 0 : phase + ftw;
    localparam signed [W-1:0] AMP = 19898;   // round(32767 / 1.646760258)
    cordic_rot #(.W(W), .AW(16), .ITER(ITER)) u (
        .clk(clk), .xi(AMP), .yi({W{1'b0}}), .zi(phase[PW-1 -: 16]),
        .xo(cos_o), .yo(sin_o));
endmodule
