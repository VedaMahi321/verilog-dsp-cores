// CIC decimator (Hogenauer 1981): N integrators at the input rate, decimate by R,
// N combs (differential delay M = 1) at the output rate.
// All registers are B = W + N*ceil(log2(R)) bits wide and wrap in two's complement;
// the wraps cancel because the output fits in B bits. Output is full precision.
module cic_dec #(
    parameter W = 16, N = 3, R = 8,
    parameter B = W + N * $clog2(R)
)(
    input  wire                clk, rst, en,
    input  wire signed [W-1:0] x,
    output reg  signed [B-1:0] y,
    output reg                 valid
);
    reg signed [B-1:0] integ [0:N-1];
    reg signed [B-1:0] comb_d [0:N-1];      // comb delay registers
    reg [$clog2(R)-1:0] cnt;
    integer k;
    reg signed [B-1:0] c;
    always @(posedge clk) begin
        if (rst) begin
            for (k = 0; k < N; k = k + 1) begin integ[k] <= 0; comb_d[k] <= 0; end
            cnt <= 0; y <= 0; valid <= 0;
        end else if (en) begin
            integ[0] <= integ[0] + {{(B-W){x[W-1]}}, x};
            for (k = 1; k < N; k = k + 1) integ[k] <= integ[k] + integ[k-1];
            valid <= 0;
            if (cnt == R - 1) begin
                cnt <= 0;
                // combs on the last integrator output (value before this edge)
                c = integ[N-1];
                for (k = 0; k < N; k = k + 1) begin
                    comb_d[k] <= c;
                    c = c - comb_d[k];
                end
                y <= c;
                valid <= 1;
            end else begin
                cnt <= cnt + 1;
            end
        end
    end
endmodule
