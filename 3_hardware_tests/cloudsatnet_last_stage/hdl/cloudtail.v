// Last stage of CloudSatNet (published 4-bit EXSI model), hand-written RTL twin of the HLS version.
// conv 6->8, conv 8->6, conv 6->6 + max-pool 4, dense 24->512, dense 512->2, on one engine of
// 24 multipliers shared by the convolutions (one kernel column per clock) and the first dense layer.
// In: 64 beats of 6 x 4-bit activations. Out: {logit1, logit0} in Q8.24; cloudy if logit1 > logit0.
`timescale 1ns/1ps
module cloudtail (
    input  wire        ap_clk,
    input  wire        ap_rst_n,
    input  wire [23:0] feat_in_TDATA,
    input  wire        feat_in_TVALID,
    output wire        feat_in_TREADY,
    output wire [63:0] dec_out_TDATA,
    output wire        dec_out_TVALID,
    input  wire        dec_out_TREADY
);
    (* rom_style = "block" *) reg [191:0] w1rom [0:511];   // dense 1 weights, 24 x 8 bit
    (* rom_style = "block" *) reg [31:0]  m2rom [0:511];   // {w2[1], w2[0], M1}
`include "cloudtail_rom.vh"

    localparam S_LOAD = 3'd0, S_CONV = 3'd1, S_CDRAIN = 3'd2, S_POOLQ = 3'd3,
               S_DENSE = 3'd4, S_DDRAIN = 3'd5, S_LOGIT = 3'd6, S_OUT = 3'd7;
    reg [2:0] state;
    reg [1:0] l;                          // conv layer 0..2
    reg [5:0] p;                          // pixel {y, x}
    reg [2:0] o;                          // output channel
    reg [1:0] c;                          // kernel column
    reg [8:0] n;                          // dense neuron
    reg [4:0] cnt;                        // drain / pool / logit counter
    wire take = feat_in_TVALID & feat_in_TREADY;
    assign feat_in_TREADY = ap_rst_n & (state == S_LOAD);
    assign dec_out_TVALID = (state == S_OUT);

    wire [2:0] nout_m1 = (l == 0) ? 3'd7 : 3'd5;
    wire [4:0] obase   = (l == 0) ? 5'd0 : (l == 1) ? 5'd8 : 5'd14;

    // ---- feature maps: buffers A and B, three read copies each (rows y-1, y, y+1)
    reg         fwe_a, fwe_b;
    reg  [5:0]  fwa;
    reg  [31:0] fwd;
    wire signed [4:0] xx = $signed({2'b0, p[2:0]}) + $signed({3'b0, c}) - 5'sd1;
    wire [95:0] rows;
    genvar gi;
    generate for (gi = 0; gi < 3; gi = gi + 1) begin : g_fm
        reg [31:0] ma [0:63];
        reg [31:0] mb [0:63];
        always @(posedge ap_clk) begin
            if (fwe_a) ma[fwa] <= fwd;
            if (fwe_b) mb[fwa] <= fwd;
        end
        wire signed [4:0] yy = $signed({2'b0, p[5:3]}) + gi - 5'sd1;
        wire in = (yy >= 0) && (yy < 8) && (xx >= 0) && (xx < 8);
        wire [5:0] ra = {yy[2:0], xx[2:0]};
        assign rows[32*gi +: 32] = !in ? 32'd0 : l[0] ? mb[ra] : ma[ra];
    end endgenerate

    // ---- stage 1: operands
    reg  [95:0]  pix1;
    reg  [95:0]  cw1;
    reg  [191:0] w1q;
    reg  [95:0]  d;                       // 24 pooled 4-bit activations
    wire conv_v = (state == S_CONV), dense_v = (state == S_DENSE);
    reg  [6:1] cv;                        // conv valid pipeline
    reg  [9:1] dv;                        // dense valid pipeline
    reg  [13:0] tag [1:6];                // {l, o, 0, p, last, first} for conv
    reg  [8:0]  nq [1:4];
    // ---- stage 2..4: products, partial sums, sum
    reg  signed [12:0] pr [0:23];
    reg  signed [15:0] ps [0:5];
    reg  signed [17:0] sum4;
    reg  signed [13:0] acc;
    // ---- dense tail
    reg  [16:0] r5;
    reg  [31:0] m2q;
    reg  [15:0] w2d6, w2d7;
    reg  [33:0] m6;
    reg  [7:0]  h7;
    reg  signed [16:0] q0, q1;
    reg  signed [26:0] a0, a1;
    reg  signed [31:0] lg0, lg1;
    assign dec_out_TDATA = {lg1, lg0};

    reg  signed [13:0] pool [0:23];
    reg  [31:0] word;

    // threshold unit, shared by the conv outputs and the pooled values
    wire [1:0] tl = tag[5][13:12];
    wire [2:0] to = tag[5][11:9];
    wire [5:0] tp = tag[5][7:2];
    wire       tlast = tag[5][1];
    wire signed [13:0] tin = (state == S_POOLQ) ? pool[cnt] : acc;
    wire [4:0] tsel = (state == S_POOLQ) ? 5'd14 + cnt[4:2] : (tl == 0) ? {2'b0, to} : 5'd8 + to;
    wire [209:0] tw = thr_rom(tsel);
    reg  [3:0] tq, tq6;                   // stage 6: registered quantiser output
    wire [1:0] wl = tag[6][13:12];
    wire [2:0] wo = tag[6][11:9];
    integer t;
    always @(*) begin
        tq = 0;
        for (t = 0; t < 15; t = t + 1) tq = tq + (tin >= $signed(tw[14*t +: 14]));
    end
    wire [31:0] word_n = word | ({28'd0, tq6} << {wo, 2'b00});
    wire olast = (wo == ((wl == 0) ? 3'd7 : 3'd5));
    wire [4:0] pq = {to, tp[5], tp[2]};
    wire pfirst = (tp[4:3] == 0) && (tp[1:0] == 0);
    reg  signed [43:0] lp;                // logit product, then offset one cycle later
    wire signed [43:0] lm = lp + (cnt[1] ? B2_1 : B2_0);
    wire [14:0] v6 = (m6 + 34'd262144) >> 19;

    integer i;
    always @(posedge ap_clk) begin
        // ------------------------------------------------ datapath (no reset needed)
        pix1 <= dense_v ? d : rows;
        cw1  <= conv_w(obase + o, c);
        w1q  <= w1rom[n];
        tag[1] <= {l, o, 1'b0, p, c == 2, c == 0};
        for (i = 2; i < 7; i = i + 1) tag[i] <= tag[i-1];
        nq[1] <= n;
        for (i = 2; i < 5; i = i + 1) nq[i] <= nq[i-1];
        for (i = 0; i < 24; i = i + 1)
            pr[i] <= $signed({1'b0, pix1[4*i +: 4]}) *
                     (dv[1] ? $signed(w1q[8*i +: 8]) : $signed({{4{cw1[4*i+3]}}, cw1[4*i +: 4]}));
        for (i = 0; i < 6; i = i + 1) ps[i] <= pr[4*i] + pr[4*i+1] + pr[4*i+2] + pr[4*i+3];
        sum4 <= ps[0] + ps[1] + ps[2] + ps[3] + ps[4] + ps[5];
        if (cv[4]) acc <= tag[4][0] ? sum4[13:0] : acc + sum4[13:0];
        tq6 <= tq;
        r5  <= sum4[17] ? 17'd0 : sum4[16:0];
        m2q <= m2rom[nq[4]];
        m6  <= r5 * m2q[15:0];
        w2d6 <= m2q[31:16]; w2d7 <= w2d6;
        h7  <= (v6 > 255) ? 8'd255 : v6[7:0];
        lp  <= (cnt[1] ? a1 : a0) * (cnt[1] ? K2_1 : K2_0);
        q0  <= $signed({1'b0, h7}) * $signed(w2d7[7:0]);
        q1  <= $signed({1'b0, h7}) * $signed(w2d7[15:8]);

        // ------------------------------------------------ control
        fwe_a <= 1'b0; fwe_b <= 1'b0;
        if (!ap_rst_n) begin
            state <= S_LOAD; l <= 0; p <= 0; o <= 0; c <= 0; n <= 0; cnt <= 0; cv <= 0; dv <= 0;
            word <= 0; a0 <= 0; a1 <= 0; lg0 <= 0; lg1 <= 0; d <= 0;
        end else begin
            cv <= {cv[5:1], conv_v};
            dv <= {dv[8:1], dense_v};
            if (cv[5] && tlast && tl == 2 && (pfirst || acc > pool[pq])) pool[pq] <= acc;   // max-pool
            if (cv[6] && tag[6][1] && wl != 2) begin        // one conv output finished
                word <= olast ? 32'd0 : word_n;
                if (olast) begin fwd <= word_n; fwa <= tag[6][7:2]; fwe_a <= wl[0]; fwe_b <= ~wl[0]; end
            end
            if (dv[8]) begin a0 <= a0 + q0; a1 <= a1 + q1; end

            case (state)
            S_LOAD: if (take) begin
                        fwd <= {8'd0, feat_in_TDATA}; fwa <= p; fwe_a <= 1'b1;
                        p <= p + 1;
                        if (p == 63) begin l <= 2'd3; o <= 0; c <= 0; cnt <= 0; state <= S_CDRAIN; end  // 3 + 1 -> layer 0
                    end
            S_CONV: if (c == 2) begin
                        c <= 0;
                        if (o == nout_m1) begin
                            o <= 0; p <= p + 1;
                            if (p == 63) begin cnt <= 0; state <= S_CDRAIN; end
                        end else o <= o + 1;
                    end else c <= c + 1;
            S_CDRAIN: begin                                 // let the last writes land
                        cnt <= cnt + 1;
                        if (cnt == 8) begin
                            cnt <= 0;
                            if (l == 2) state <= S_POOLQ;
                            else begin l <= l + 1; state <= S_CONV; end
                        end
                    end
            S_POOLQ: begin
                        if (cnt != 0) d[{cnt - 5'd1, 2'b00} +: 4] <= tq6;
                        cnt <= cnt + 1;
                        if (cnt == 24) begin n <= 0; a0 <= 0; a1 <= 0; state <= S_DENSE; end
                    end
            S_DENSE: begin
                        n <= n + 1;
                        if (n == 511) begin cnt <= 0; state <= S_DDRAIN; end
                    end
            S_DDRAIN: begin
                        cnt <= cnt + 1;
                        if (cnt == 11) begin cnt <= 0; state <= S_LOGIT; end
                    end
            S_LOGIT: begin
                        if (cnt == 1) lg0 <= lm >>> 6;
                        if (cnt == 3) lg1 <= lm >>> 6;
                        cnt <= cnt + 1;
                        if (cnt == 3) state <= S_OUT;
                    end
            S_OUT: if (dec_out_TREADY) begin p <= 0; state <= S_LOAD; end
            endcase
        end
    end
endmodule
