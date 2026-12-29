// ESPERTA solar-storm warning in hand-written RTL: six logistic models computed one after the other with a
// single shared multiplier. Same ports, number formats and results as the HLS version.
// P > threshold is computed as offset + b1*x + b2*y + b3*x*y > 0, see vectors/gen_vectors.py.
//   t = 0, 1: convert the two fp32 inputs     t = 2: x*y     t = 5..22: 18 products     t = 26: result
//   A product takes: operand registers, product register, sum register, comparison.
// Signals to probe: t, k, j, eta, mask, ap_start, ap_done, warn_ap_vld
`timescale 1ns/1ps
module esperta (
    input  wire        ap_clk,
    input  wire        ap_rst,
    input  wire        ap_start,
    output wire        ap_done,
    output wire        ap_idle,
    output wire        ap_ready,
    input  wire [31:0] longitude,
    input  wire [31:0] sxr,
    input  wire [31:0] radio,
    output wire [5:0]  warn,
    output wire        warn_ap_vld
);
`include "esperta_coef.vh"
    reg [4:0] t;
    reg [2:0] k;                                       // model
    reg [1:0] j;                                       // term
    wire issue = (t >= 5'd5) & (t <= 5'd22);

    // ---- fp32 -> 18 fraction bits, truncated toward zero, limited to +-64; shared by both inputs
    wire [31:0] f   = (t == 5'd0) ? sxr : radio;
    wire [7:0]  e   = f[30:23];
    wire [7:0]  sh  = 8'd132 - e;
    wire [23:0] mag = (e > 8'd132) ? 24'hffffff : (e < 8'd109) ? 24'd0 : {1'b1, f[22:0]} >> sh[4:0];
    wire signed [24:0] fx = f[31] ? -$signed({1'b0, mag}) : $signed({1'b0, mag});

    // ---- longitude band: positive floats sort like integers
    wire        east = longitude[31];
    wire [30:0] deg  = longitude[30:0];
    wire [2:0]  band = {~east & (deg >= 31'h41a00000) & (deg <= 31'h42f00000),            //   20 .. 120
                        east ? (deg <= 31'h42200000) : (deg <= 31'h41980000),             //  -40 ..  19
                        east & (deg >= 31'h42240000) & (deg <= 31'h42f00000)};            // -120 .. -41

    // ---- shared multiplier
    reg signed [24:0] x, y, xy, a, b;
    wire signed [24:0] w = weight(k, j);
    reg signed [49:0] p;
    reg signed [47:0] eta;
    reg [5:0] mask;
    reg       first1, first2, last1, last2, last3;     // first and last term of a model, along the pipeline
    reg [2:0] k1, k2, k3;
    always @(posedge ap_clk) begin
        if (t == 5'd0) x <= fx;
        if (t == 5'd1) y <= fx;
        if (t == 5'd4) xy <= p >>> 18;
        a <= (j == 2'd0) ? x : (j == 2'd1) ? y : xy;
        b <= issue ? w : y;
        p <= a * b;
        eta <= (first2 ? offset(k2) : eta) + p[47:0];
        if (last3) mask[k3] <= (eta > 0) & band[(k3 > 3'd2) ? k3 - 3'd3 : k3];
        k1 <= k; k2 <= k1; k3 <= k2;
        first1 <= issue & (j == 2'd0); first2 <= first1;
        last1  <= issue & (j == 2'd2); last2  <= last1; last3 <= last2;
    end

    // ---- control
    assign warn        = mask;
    assign warn_ap_vld = (t == 5'd26);
    assign ap_done     = warn_ap_vld;
    assign ap_ready    = warn_ap_vld;
    assign ap_idle     = (t == 5'd0) & ~ap_start;
    always @(posedge ap_clk) begin
        if (ap_rst) begin
            t <= 5'd0; k <= 3'd0; j <= 2'd0;
        end else begin
            if (t == 5'd0) t <= {4'd0, ap_start};
            else if (t >= 5'd26) t <= 5'd0;
            else t <= t + 5'd1;
            if (t == 5'd0) begin k <= 3'd0; j <= 2'd0; end
            else if (issue) begin
                j <= (j == 2'd2) ? 2'd0 : j + 2'd1;
                if (j == 2'd2) k <= k + 3'd1;
            end
        end
    end
endmodule
