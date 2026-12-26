// Half-band decimate-by-2 filter, signed fixed point.
// A half-band filter of length 4K-1 has every even-offset tap zero except the
// centre tap, which is exactly 1/2. So one output needs K multipliers (on
// pre-added symmetric pairs) plus a shift, instead of 4K-1 multipliers.
// Input Q1.(W-1). Coefficients Q1.(CW-1): HC[j*CW +: CW] is the tap at
// offset 2j+1 from the centre. One output is made for every second input
// (inputs 1, 3, 5, ... counting from 0); it is rounded half up and saturated
// and appears five clocks after the input that completes it.
module hb_dec #(
    parameter W = 16, CW = 18, K = 6,
    parameter [K*CW-1:0] HC = 0
)(
    input  wire                 clk, rst, en,
    input  wire signed [W-1:0]  x,
    output reg  signed [W-1:0]  y,
    output reg                  valid
);
    localparam NT = 4*K - 1, C = 2*K - 1;          // taps, centre index
    localparam AW = W + CW + $clog2(K + 1) + 2;
    reg signed [W-1:0] d [0:NT-2];                 // d[0] = previous input
    wire signed [W-1:0] w [0:NT-1];                // window, w[0] = current input
    assign w[0] = x;
    genvar g;
    generate for (g = 1; g < NT; g = g + 1) begin : win
        assign w[g] = d[g-1];
    end endgenerate

    // Five pipeline stages per output (pre-add, multiply, two partial sums,
    // final sum with the rounding constant, shift and saturate); valid
    // follows the data.
    // Centre tap 1/2 = 2^(CW-2) in Q1.(CW-1): a shift, no multiplier.
    localparam KA = K / 2;
    reg signed [W:0]    pre [0:K-1];
    reg signed [W-1:0]  pc;
    reg signed [AW-1:0] m [0:K-1];
    (* use_dsp = "no" *) reg signed [AW-1:0] mc, sa, sb;
    reg v1, v2, v3, v4, phase;
    reg signed [AW-1:0] ta, tb;
    integer j, k;
    always @* begin
        ta = 0; tb = mc;
        for (j = 0; j < KA; j = j + 1) ta = ta + m[j];
        for (j = KA; j < K; j = j + 1) tb = tb + m[j];
    end
    (* use_dsp = "no" *) reg signed [AW-1:0] acc;                         // sum with the rounding constant
    wire signed [AW-1:0] shr = acc >>> (CW - 1);
    localparam signed [AW-1:0] MAXV = (1 <<< (W-1)) - 1;
    localparam signed [AW-1:0] MINV = -(1 <<< (W-1));

    always @(posedge clk) begin
        if (rst) begin
            for (k = 0; k < NT-1; k = k + 1) d[k] <= 0;
            phase <= 1'b0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0; v4 <= 1'b0; valid <= 1'b0;
            y <= 0;
        end else begin
            v1 <= en & phase;
            if (en) begin
                d[0] <= x;
                for (k = 1; k < NT-1; k = k + 1) d[k] <= d[k-1];
                phase <= ~phase;
                if (phase) begin
                    for (k = 0; k < K; k = k + 1) pre[k] <= w[C - (2*k + 1)] + w[C + (2*k + 1)];
                    pc <= w[C];
                end
            end
            v2 <= v1;
            if (v1) begin
                for (k = 0; k < K; k = k + 1) m[k] <= pre[k] * $signed(HC[k*CW +: CW]);
                mc <= $signed(pc) <<< (CW - 2);
            end
            v3 <= v2;
            if (v2) begin sa <= ta; sb <= tb; end
            v4 <= v3;
            if (v3) acc <= sa + sb + (1 <<< (CW - 2));
            valid <= v4;
            if (v4) y <= (shr > MAXV) ? MAXV[W-1:0] : (shr < MINV) ? MINV[W-1:0] : shr[W-1:0];
        end
    end
endmodule
