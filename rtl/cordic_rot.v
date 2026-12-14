// Pipelined CORDIC in rotation mode: (x, y) rotated by angle z.
// Angle format: 2^AW counts = 2 pi (signed, so +/- pi). Inputs pre-rotated
// into |z| <= pi/2. Gain K = prod sqrt(1 + 2^-2i) ~ 1.6468 is NOT removed.
// Latency = ITER + 1 clocks.
module cordic_rot #(parameter W = 16, AW = 16, ITER = 14)(
    input  wire                 clk,
    input  wire signed [W-1:0]  xi, yi,
    input  wire signed [AW-1:0] zi,
    output wire signed [W+1:0]  xo, yo
);
    reg signed [W+1:0]  x [0:ITER];
    reg signed [W+1:0]  y [0:ITER];
    reg signed [AW-1:0] z [0:ITER];
    function signed [AW-1:0] atan_tab(input integer i);
        // round(atan(2^-i) / (2 pi) * 2^AW), precomputed for AW = 16
        case (i)
            0: atan_tab = 8192;  1: atan_tab = 4836; 2: atan_tab = 2555; 3: atan_tab = 1297;
            4: atan_tab = 651;   5: atan_tab = 326;  6: atan_tab = 163;  7: atan_tab = 81;
            8: atan_tab = 41;    9: atan_tab = 20;  10: atan_tab = 10;  11: atan_tab = 5;
           12: atan_tab = 3;    13: atan_tab = 1;  default: atan_tab = 0;
        endcase
    endfunction
    localparam signed [AW-1:0] QUARTER = 1 <<< (AW-2);
    always @(posedge clk) begin
        // pre-rotation by +/- pi/2 so the CORDIC sees |z| <= pi/2
        if (zi > QUARTER)       begin x[0] <= -yi; y[0] <=  xi; z[0] <= zi - QUARTER; end
        else if (zi < -QUARTER) begin x[0] <=  yi; y[0] <= -xi; z[0] <= zi + QUARTER; end
        else                    begin x[0] <=  xi; y[0] <=  yi; z[0] <= zi;           end
    end
    genvar i;
    generate for (i = 0; i < ITER; i = i + 1) begin : stage
        always @(posedge clk) begin
            if (z[i] >= 0) begin
                x[i+1] <= x[i] - (y[i] >>> i);
                y[i+1] <= y[i] + (x[i] >>> i);
                z[i+1] <= z[i] - atan_tab(i);
            end else begin
                x[i+1] <= x[i] + (y[i] >>> i);
                y[i+1] <= y[i] - (x[i] >>> i);
                z[i+1] <= z[i] + atan_tab(i);
            end
        end
    end endgenerate
    assign xo = x[ITER];
    assign yo = y[ITER];
endmodule
