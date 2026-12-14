// Transposed direct-form FIR filter, signed fixed point.
// y[n] = sum_k h[k] x[n-k].  Input Q1.(W-1), coefficients Q1.(CW-1),
// full-precision accumulator, output rounded (round half up) and saturated to W bits.
module fir_tdf #(
    parameter W = 16, CW = 16, N = 8,
    parameter [N*CW-1:0] COEFFS = 0
)(
    input  wire                 clk, rst, en,
    input  wire signed [W-1:0]  x,
    output reg  signed [W-1:0]  y
);
    localparam AW = W + CW + $clog2(N);
    reg signed [AW-1:0] z [0:N-1];
    wire signed [CW-1:0] h [0:N-1];
    genvar g;
    generate for (g = 0; g < N; g = g + 1) begin : coef
        assign h[g] = COEFFS[(N-1-g)*CW +: CW];
    end endgenerate

    integer k;
    wire signed [AW-1:0] acc = z[0] + x * h[0];
    wire signed [AW-1:0] rnd = acc + (1 <<< (CW-2));
    wire signed [AW-1:0] shr = rnd >>> (CW-1);
    localparam signed [AW-1:0] MAXV = (1 <<< (W-1)) - 1;
    localparam signed [AW-1:0] MINV = -(1 <<< (W-1));
    always @(posedge clk) begin
        if (rst) begin
            for (k = 0; k < N; k = k + 1) z[k] <= 0;
            y <= 0;
        end else if (en) begin
            for (k = 0; k < N-1; k = k + 1) z[k] <= z[k+1] + x * h[k+1];
            z[N-1] <= 0;
            y <= (shr > MAXV) ? MAXV[W-1:0] : (shr < MINV) ? MINV[W-1:0] : shr[W-1:0];
        end
    end
endmodule
