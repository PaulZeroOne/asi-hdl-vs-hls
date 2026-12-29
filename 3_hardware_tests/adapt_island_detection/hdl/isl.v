// ADAPT island detection + centroiding, hand-written RTL.
// Same function and ports as the published HLS stage (Sudvarg et al., CF'24, kernel version 5):
//   in : 20 beats per event, 16 channels x int32, integral 0..3 outer, ALPHA 0..4 inner
//   out: the same 20 beats, then one centroid {count, signal, position}, all modulo 2^16
// Only integral 3 (80 channels) is analysed. position = sum(ch * value) / sum(value).
//
// Pipeline (no DSPs, no RAM):
//   D  input register, also the integ_out register
//   P1 seven 4-input sums + non-zero flags      P2 beat signal, partial weights, island starts
//   P3 beat position, island count of the beat  P4 event accumulators
//   DIV 16-cycle restoring divider -> cent_out
// ch = 16*alpha + c, so sum(ch*v) = 16*alpha*sum(v) + sum(c*v); sum(c*v) needs only adders.
`timescale 1ns/1ps
module isl (
    input  wire         ap_clk,
    input  wire         ap_rst_n,
    input  wire [511:0] merged_integrals_TDATA,
    input  wire         merged_integrals_TVALID,
    output wire         merged_integrals_TREADY,
    output reg  [511:0] integ_out_TDATA,
    output reg          integ_out_TVALID,
    input  wire         integ_out_TREADY,
    output wire [47:0]  cent_out_TDATA,
    output reg          cent_out_TVALID,
    input  wire         cent_out_TREADY
);
    // ---- input beat counter and handshake
    reg  [4:0] beat;                       // 0..19
    reg        busy;                       // a centroid is in the pipeline or waiting at the output
    wire       last  = (beat == 5'd19);
    wire       use_b = (beat >= 5'd15);    // integral 3
    assign merged_integrals_TREADY = ap_rst_n & (~integ_out_TVALID | integ_out_TREADY) & ~((beat == 5'd15) & busy);   // keep the accumulators until the centroid is read
    wire       take  = merged_integrals_TVALID & merged_integrals_TREADY;
    wire       cent_done = cent_out_TVALID & cent_out_TREADY;

    // control travelling with the data: valid, first, last, ALPHA number
    reg       v0, v1, v2, v3, v4;
    (* shreg_extract = "no" *) reg f0, f1, f2, f3;   // plain flip-flops, so every bit can be injected
    (* shreg_extract = "no" *) reg l0, l1, l2, l3;
    reg [2:0] a0, a1, a2;

    // ---- P1
    wire [15:0] x [0:15];
    wire [15:0] nz;
    genvar g;
    generate for (g = 0; g < 16; g = g + 1) begin : ch
        assign x[g]  = integ_out_TDATA[32*g +: 16];
        assign nz[g] = |integ_out_TDATA[32*g +: 32];
    end endgenerate
    reg [15:0] g0, g1, g2, g3, h1, h2, h3, nz1;
    // ---- P2
    reg [15:0] sig2, wa2, wb2, st2;
    reg        prev;                       // last channel of the previous beat was non-zero
    wire       prev_in = f1 ? 1'b0 : prev;
    // ---- P3
    reg [15:0] sig3, pos3;
    reg [4:0]  n3;
    wire [15:0] a_sig = (a2[0] ? {sig2[11:0], 4'b0} : 16'd0) + (a2[1] ? {sig2[10:0], 5'b0} : 16'd0)
                      + (a2[2] ? {sig2[9:0], 6'b0} : 16'd0);
    integer i;
    reg [4:0] pc;
    always @(*) begin
        pc = 5'd0;
        for (i = 0; i < 16; i = i + 1) pc = pc + st2[i];
    end
    // ---- P4 and divider
    reg [15:0] cnt, pos, sig;
    reg [3:0]  dbit;
    reg        dividing;
    reg [15:0] rem, quo;                   // quo starts as the dividend and is shifted out
    wire [16:0] rem_sh = {rem, quo[15]};
    wire [16:0] diff   = rem_sh - {1'b0, sig};
    assign cent_out_TDATA = {cnt, sig, quo};

    // datapath registers carry no reset
    always @(posedge ap_clk) begin
        if (take) begin integ_out_TDATA <= merged_integrals_TDATA; a0 <= beat - 5'd15; f0 <= (beat == 5'd15); l0 <= last; end
        // P1: rows and columns of the 4 x 4 channel grid
        g0 <= x[0]  + x[1]  + x[2]  + x[3];
        g1 <= x[4]  + x[5]  + x[6]  + x[7];
        g2 <= x[8]  + x[9]  + x[10] + x[11];
        g3 <= x[12] + x[13] + x[14] + x[15];
        h1 <= x[1]  + x[5]  + x[9]  + x[13];
        h2 <= x[2]  + x[6]  + x[10] + x[14];
        h3 <= x[3]  + x[7]  + x[11] + x[15];
        nz1 <= nz; a1 <= a0; f1 <= f0; l1 <= l0;
        // P2: sum(c*v) = (h1 + 2h2 + 3h3) + 4(g1 + 2g2 + 3g3)
        sig2 <= g0 + g1 + g2 + g3;
        wa2  <= h1 + {h2[14:0], 1'b0} + h3 + {h3[14:0], 1'b0};
        wb2  <= g1 + {g2[14:0], 1'b0} + g3 + {g3[14:0], 1'b0};
        st2  <= nz1 & ~{nz1[14:0], prev_in};
        if (v1) prev <= nz1[15];
        a2 <= a1; f2 <= f1; l2 <= l1;
        // P3
        sig3 <= sig2;
        pos3 <= wa2 + {wb2[13:0], 2'b0} + a_sig;
        n3   <= pc; f3 <= f2; l3 <= l2;
        // P4
        if (v3) begin
            cnt <= (f3 ? 16'd0 : cnt) + n3;
            pos <= (f3 ? 16'd0 : pos) + pos3;
            sig <= (f3 ? 16'd0 : sig) + sig3;
        end
        // divider
        if (v4) begin rem <= 16'd0; quo <= pos; dbit <= 4'd15; end
        else if (dividing) begin
            rem <= diff[16] ? rem_sh[15:0] : diff[15:0];
            quo <= {quo[14:0], ~diff[16]};
            dbit <= dbit - 4'd1;
        end
        if (v4 && cnt == 16'd0) begin quo <= 16'd0; sig <= 16'd0; end   // no island: write zeros
    end

    // control registers are reset
    always @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            beat <= 5'd0; busy <= 1'b0; integ_out_TVALID <= 1'b0; cent_out_TVALID <= 1'b0; dividing <= 1'b0;
            v0 <= 1'b0; v1 <= 1'b0; v2 <= 1'b0; v3 <= 1'b0; v4 <= 1'b0;
        end else begin
            if (take) beat <= last ? 5'd0 : beat + 5'd1;
            if (take) integ_out_TVALID <= 1'b1; else if (integ_out_TREADY) integ_out_TVALID <= 1'b0;
            v0 <= take & use_b; v1 <= v0; v2 <= v1; v3 <= v2; v4 <= v3 & l3;
            if (take & last) busy <= 1'b1; else if (cent_done) busy <= 1'b0;
            if (cent_done) cent_out_TVALID <= 1'b0;
            if (v4) begin
                if (cnt == 16'd0) cent_out_TVALID <= 1'b1; else dividing <= 1'b1;
            end else if (dividing && dbit == 4'd0) begin
                dividing <= 1'b0; cent_out_TVALID <= 1'b1;
            end
        end
    end
endmodule
