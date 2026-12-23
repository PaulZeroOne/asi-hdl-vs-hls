// ESPERTA SEP warning block, hand-written RTL twin of the HLS version.
// P > th is rewritten as eta - logit(th) > 0 with
//   eta = b0 + b1*x2 + b2*x3 + b3*x2*x3,  x2 = log10 X, x3 = log10 R,
// in fixed point (inputs fp32 -> Q12.20, weights Q8.24, sums Q20.44).
// The longitude only selects the band. One shared multiplier: 1 cycle for x2*x3,
// then 3 cycles per model, 6 models per flare.
`timescale 1ns/1ps
module esperta (
    input  wire         ap_clk,
    input  wire         ap_rst_n,
    input  wire [127:0] flare_in_TDATA,
    input  wire         flare_in_TVALID,
    output wire         flare_in_TREADY,
    output wire [7:0]   warn_out_TDATA,
    output wire         warn_out_TVALID,
    input  wire         warn_out_TREADY
);
`include "esperta_coef.vh"
    localparam S_IN = 2'd0, S_MAC = 2'd1, S_OUT = 2'd2, S_X = 2'd3;

    // fp32 -> signed Q12.20, truncated toward zero, saturated
    function signed [31:0] f2q(input [31:0] f);
        reg [23:0] m; integer sh; reg [55:0] mag;
        begin
            m = {1'b1, f[22:0]};
            sh = f[30:23] - 130;                 // exponent - bias - 23 + 20
            if (f[30:23] == 0) mag = 0;
            else if (sh >= 8) mag = 56'h7fffffff;
            else if (sh >= 0) mag = m << sh;
            else if (sh > -24) mag = m >> (-sh);
            else mag = 0;
            if (mag > 56'h7fffffff) mag = 56'h7fffffff;
            f2q = f[31] ? -$signed(mag[31:0]) : $signed(mag[31:0]);
        end
    endfunction

    function signed [31:0] coef(input [2:0] k, input [1:0] j);   // j = 0,1,2 -> b1,b2,b3
        case ({k, j})
            {3'd0,2'd0}: coef = B1_0; {3'd0,2'd1}: coef = B2_0; {3'd0,2'd2}: coef = B3_0;
            {3'd1,2'd0}: coef = B1_1; {3'd1,2'd1}: coef = B2_1; {3'd1,2'd2}: coef = B3_1;
            {3'd2,2'd0}: coef = B1_2; {3'd2,2'd1}: coef = B2_2; {3'd2,2'd2}: coef = B3_2;
            {3'd3,2'd0}: coef = B1_3; {3'd3,2'd1}: coef = B2_3; {3'd3,2'd2}: coef = B3_3;
            {3'd4,2'd0}: coef = B1_4; {3'd4,2'd1}: coef = B2_4; {3'd4,2'd2}: coef = B3_4;
            {3'd5,2'd0}: coef = B1_5; {3'd5,2'd1}: coef = B2_5; {3'd5,2'd2}: coef = B3_5;
            default: coef = 0;
        endcase
    endfunction

    function signed [63:0] cterm(input [2:0] k);
        case (k)
            3'd0: cterm = C_0; 3'd1: cterm = C_1; 3'd2: cterm = C_2;
            3'd3: cterm = C_3; 3'd4: cterm = C_4; default: cterm = C_5;
        endcase
    endfunction

    reg  [1:0]  state;
    reg  signed [31:0] x [0:2];
    reg  [2:0]  band;                    // east, intermediate, west
    reg  [2:0]  k;
    reg  [1:0]  j;
    reg  signed [63:0] acc;
    reg  [7:0]  mask;

    assign flare_in_TREADY = ap_rst_n & (state == S_IN);
    assign warn_out_TVALID = (state == S_OUT);
    assign warn_out_TDATA  = mask;

    wire signed [31:0] lon = f2q(flare_in_TDATA[31:0]);
    localparam signed [31:0] D = 32'sd1048576;           // 1 degree in Q12.20
    wire signed [31:0] ma = (state == S_X) ? x[0] : x[j];
    wire signed [31:0] mb = (state == S_X) ? x[1] : coef(k, j);
    wire signed [63:0] prod = ma * mb;                   // the shared multiplier
    wire in_band = (k == 0 || k == 3) ? band[0] : (k == 1 || k == 4) ? band[1] : band[2];
    wire signed [63:0] acc_next = ((j == 0) ? cterm(k) : acc) + prod;

    always @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            state <= S_IN; k <= 0; j <= 0; acc <= 0; mask <= 0; band <= 0;
            x[0] <= 0; x[1] <= 0; x[2] <= 0;
        end else case (state)
            S_IN: if (flare_in_TVALID) begin
                      x[0] <= f2q(flare_in_TDATA[63:32]);
                      x[1] <= f2q(flare_in_TDATA[95:64]);
                      band[0] <= (lon >= -120*D) && (lon <= -41*D);
                      band[1] <= (lon >= -40*D)  && (lon <= 19*D);
                      band[2] <= (lon >= 20*D)   && (lon <= 120*D);
                      k <= 0; j <= 0; mask <= 0;
                      state <= S_X;
                  end
            S_X:  begin
                      x[2] <= prod >>> 20;               // Q24.40 -> Q12.20
                      state <= S_MAC;
                  end
            S_MAC: begin
                      acc <= acc_next;
                      if (j == 2) begin
                          mask[k] <= in_band && (acc_next > 0);   // P_k > th_k
                          j <= 0;
                          if (k == 5) state <= S_OUT; else k <= k + 1;
                      end else j <= j + 1;
                  end
            S_OUT: if (warn_out_TREADY) state <= S_IN;
            default: state <= S_IN;
        endcase
    end
endmodule
