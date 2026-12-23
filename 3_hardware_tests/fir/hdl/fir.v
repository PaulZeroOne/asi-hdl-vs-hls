// 16-tap FIR, hand-written RTL. Same ports and arithmetic as the HLS version
// (16-bit in, Q15 coefficients, 36-bit accumulator, out = acc >>> 15, 32-bit).
// Pipeline: shift register -> 16 products -> 4 partial sums -> output (3 cycles).
`timescale 1ns/1ps
module fir (
    input  wire        ap_clk,
    input  wire        ap_rst_n,
    input  wire [15:0] x_in_TDATA,
    input  wire        x_in_TVALID,
    output wire        x_in_TREADY,
    output reg  [31:0] y_out_TDATA,
    output wire        y_out_TVALID,
    input  wire        y_out_TREADY
);
    localparam N = 16;

    function signed [15:0] coef(input integer i);
        case (i)
            0: coef = 0;      1: coef = 183;    2: coef = 259;    3: coef = -541;
            4: coef = -1665;  5: coef = 0;      6: coef = 6025;   7: coef = 12124;
            8: coef = 12124;  9: coef = 6025;  10: coef = 0;     11: coef = -1665;
           12: coef = -541;  13: coef = 259;   14: coef = 183;   15: coef = 0;
            default: coef = 0;
        endcase
    endfunction

    reg signed [15:0] sr [0:N-1];
    reg signed [31:0] p  [0:N-1];
    reg signed [35:0] s  [0:3];
    reg v0, v1, v2, v3;

    // stall the whole pipeline while the output word is waiting to be taken
    wire ce = ~v3 | y_out_TREADY;
    assign x_in_TREADY  = ce & ap_rst_n;
    assign y_out_TVALID = v3;

    wire signed [35:0] acc = s[0] + s[1] + s[2] + s[3];

    integer i;
    always @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            for (i = 0; i < N; i = i + 1) sr[i] <= 16'sd0;
            v0 <= 1'b0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0;
        end else if (ce) begin
            // stage 0: accept a sample
            v0 <= x_in_TVALID;
            if (x_in_TVALID) begin
                for (i = N - 1; i > 0; i = i - 1) sr[i] <= sr[i - 1];
                sr[0] <= x_in_TDATA;
            end
            // stage 1: products
            for (i = 0; i < N; i = i + 1) p[i] <= sr[i] * coef(i);
            v1 <= v0;
            // stage 2: four partial sums of four products
            for (i = 0; i < 4; i = i + 1)
                s[i] <= p[4*i] + p[4*i+1] + p[4*i+2] + p[4*i+3];
            v2 <= v1;
            // stage 3: final sum and scaling
            y_out_TDATA <= acc >>> 15;
            v3 <= v2;
        end
    end
endmodule
