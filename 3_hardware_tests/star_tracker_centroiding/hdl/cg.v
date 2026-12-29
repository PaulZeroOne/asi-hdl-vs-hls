// Centre-of-gravity star centroiding in hand-written RTL, structured as the VHDL version of Panousopoulos et al.
// (JRTIP 21:16, 2024): input block with two multiply-accumulate units and an accumulator in DSP blocks, one shared
// radix-2 divider, and an output block that adds the absolute position. One star every N*N + 3 clocks.
// The authors' divider and FIFOs are vendor cores, and that divider is encrypted, so both are replaced by plain RTL:
//   - 24 quotient bits in 4 stages of 6 clocks, so a new division starts every 6 clocks;
//   - a holding register instead of the FIFOs. The absolute position travels with its division.
// Signals to probe: st, cnt, sx, sy, s, hold, ph, v, cent_din, cent_write, pix_read
`timescale 1ns/1ps
module cg (
    input  wire        ap_clk,
    input  wire        ap_rst,
    input  wire        ap_start,
    output wire        ap_done,
    output wire        ap_idle,
    output wire        ap_ready,
    input  wire [15:0] pix_dout,
    input  wire        pix_empty_n,
    output wire        pix_read,
    output wire [13:0] cent_din,
    input  wire        cent_full_n,
    output wire        cent_write
);
    // ---- input block: N, X, Y, then the pixels
    localparam GET_N = 2'd0, GET_X = 2'd1, GET_Y = 2'd2, PIXELS = 2'd3;
    reg  [1:0]  st;
    reg  [2:0]  n, dx, dy;
    reg  [4:0]  cnt;                                   // pixels still to come after this one
    reg  [9:0]  x0, y0;
    reg  [1:0]  hold;                                  // divisions still waiting in the holding register
    wire        last_pix = (st == PIXELS) & (cnt == 5'd0);
    assign      pix_read = pix_empty_n & ((st == GET_N) ? ap_start : ~(last_pix & (hold != 2'd0)));

    reg         v1, first1, last1, done;
    reg  [11:0] p1;
    reg  [2:0]  dx1, dy1;
    (* use_dsp = "yes" *) reg [19:0] sx, sy;
    (* use_dsp = "yes" *) reg [16:0] s;
    reg         first;
    always @(posedge ap_clk) begin
        p1 <= pix_dout[11:0]; dx1 <= dx; dy1 <= dy;
        if (v1) begin
            sx <= (first1 ? 20'd0 : sx) + p1 * dx1;
            sy <= (first1 ? 20'd0 : sy) + p1 * dy1;
            s  <= (first1 ? 17'd0 : s)  + p1;
        end
        if (pix_read) case (st)
            GET_N:  begin n <= pix_dout[2:0]; cnt <= pix_dout[2:0] * pix_dout[2:0] - 5'd1; dx <= 3'd0; dy <= 3'd0; first <= 1'b1; end
            GET_X:  x0 <= pix_dout[9:0];
            GET_Y:  y0 <= pix_dout[9:0];
            PIXELS: begin
                        first <= 1'b0; cnt <= cnt - 5'd1;
                        if (dx == n - 3'd1) begin dx <= 3'd0; dy <= dy + 3'd1; end else dx <= dx + 3'd1;
                    end
        endcase
        first1 <= first; last1 <= last_pix;
    end

    // ---- holding register: x division first, then y
    reg  [19:0] hnum, hnum_y;
    reg  [16:0] hden;
    reg  [9:0]  hbase, hbase_y;
    reg  [2:0]  ph;                                    // clock 0..5 of the current divider step
    reg  [3:0]  v;                                     // divider stage holds a division
    reg         ov;                                    // output register holds a result
    wire        go = ~(ov & ~cent_full_n);             // the divider waits while the output is blocked
    wire        shift = go & (ph == 3'd0);
    reg  [9:0]  xa, ya;                                // position of the star whose sums are finishing
    always @(posedge ap_clk) begin
        if (last1) begin xa <= x0; ya <= y0; end
        if (done) begin hnum <= sx; hnum_y <= sy; hden <= s; hbase <= xa; hbase_y <= ya; end
        else if (shift & (hold != 2'd0)) begin hnum <= hnum_y; hbase <= hbase_y; end
    end

    // ---- divider: every stage makes 6 quotient bits; nq shifts the numerator out and the quotient in
    reg  [16:0] rem [0:3];
    reg  [23:0] nq  [0:3];
    reg  [16:0] den [0:3];
    reg  [9:0]  base [0:3];
    genvar g;
    generate for (g = 0; g < 4; g = g + 1) begin : stage
        wire        load = (ph == 3'd0);
        wire [16:0] r_in, d_in; wire [23:0] q_in; wire [9:0] b_in;
        if (g == 0) begin
            assign r_in = load ? 17'd0 : rem[0];
            assign q_in = load ? {hnum, 4'd0} : nq[0];
            assign d_in = load ? hden : den[0];
            assign b_in = hbase;
        end else begin
            assign r_in = load ? rem[g-1] : rem[g];
            assign q_in = load ? nq[g-1]  : nq[g];
            assign d_in = load ? den[g-1] : den[g];
            assign b_in = base[g-1];
        end
        wire [17:0] t   = {r_in, q_in[23]};
        wire [18:0] sub = {1'b0, t} - {2'b0, d_in};
        always @(posedge ap_clk) if (go) begin
            rem[g] <= sub[18] ? t[16:0] : sub[16:0];
            nq[g]  <= {q_in[22:0], ~sub[18]};
            den[g] <= d_in;
            if (load) base[g] <= b_in;
        end
    end endgenerate

    // ---- output block
    reg  [13:0] od;
    reg         axis;                                  // 0: x comes next, 1: y
    always @(posedge ap_clk) if (shift) od <= {base[3], 4'd0} + nq[3][13:0];
    assign cent_din   = od;
    assign cent_write = ov & cent_full_n;
    assign ap_ready   = pix_read & last_pix;
    assign ap_done    = cent_write & axis;
    assign ap_idle    = (st == GET_N) & ~ap_start & ~v1 & ~done & (hold == 2'd0) & (v == 4'd0) & ~ov;

    // ---- control
    always @(posedge ap_clk) begin
        if (ap_rst) begin
            st <= GET_N; v1 <= 1'b0; done <= 1'b0; hold <= 2'd0; ph <= 3'd0; v <= 4'd0; ov <= 1'b0; axis <= 1'b0;
        end else begin
            if (pix_read && (st != PIXELS || last_pix)) st <= st + 2'd1;
            v1   <= pix_read & (st == PIXELS);
            done <= v1 & last1;
            if (done) hold <= 2'd2;
            else if (shift & (hold != 2'd0)) hold <= hold - 2'd1;
            if (go) begin                              // with nothing to divide the step counter waits at 0
                if (ph != 3'd0) ph <= (ph == 3'd5) ? 3'd0 : ph + 3'd1;
                else if ((hold != 2'd0) | (v[2:0] != 3'd0)) ph <= 3'd1;
            end
            if (shift) v <= {v[2:0], hold != 2'd0};
            if (shift) ov <= v[3];
            else if (cent_write) ov <= 1'b0;
            if (cent_write) axis <= ~axis;
        end
    end
endmodule
