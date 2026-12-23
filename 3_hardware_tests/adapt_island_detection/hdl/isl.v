// ADAPT island detection + centroiding, hand-written RTL twin of the published HLS stage.
// Integral beats pass straight through (one per clock). On the five beats of integral 3
// (80 channels) it counts islands of consecutive non-zero channels and accumulates
// position = sum(pos * value) and signal = sum(value), both modulo 2^16 as in the C code;
// then a 16-cycle restoring divider gives position / signal.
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
    reg  [4:0]  bcnt;                 // beat within the event, 0..19
    reg         carry;                // last channel of the previous beat was non-zero
    reg  [15:0] cnt, pos_acc, sig_acc;
    reg         dividing;
    reg  [4:0]  dbit;
    reg  [15:0] dvd, dvs, rem, quo;
    reg  [15:0] c_pos, c_sig, c_cnt;

    wire busy = dividing | cent_out_TVALID;
    assign merged_integrals_TREADY = ap_rst_n & (~integ_out_TVALID | integ_out_TREADY) & ~(bcnt == 0 & busy);
    wire take = merged_integrals_TVALID & merged_integrals_TREADY;
    wire use_beat = (bcnt >= 5'd15);                 // integral 3, ALPHA = bcnt - 15
    wire [2:0] alpha = bcnt - 5'd15;
    wire first = (bcnt == 5'd15);

    // per-beat island starts, position and signal contributions (16 channels in parallel)
    reg [15:0] nz;
    reg [4:0]  starts;
    reg [15:0] dpos, dsig;
    integer c;
    always @(*) begin
        starts = 0; dpos = 0; dsig = 0;
        for (c = 0; c < 16; c = c + 1) begin
            nz[c] = |merged_integrals_TDATA[32*c +: 32];
            dsig = dsig + merged_integrals_TDATA[32*c +: 16];
            dpos = dpos + ({alpha, 4'b0} + c) * merged_integrals_TDATA[32*c +: 16];
        end
        for (c = 0; c < 16; c = c + 1)
            if (nz[c] && !((c == 0) ? (first ? 1'b0 : carry) : nz[c-1])) starts = starts + 1;
    end
    wire [15:0] cnt_n = (first ? 16'd0 : cnt) + starts;
    wire [15:0] pos_n = (first ? 16'd0 : pos_acc) + dpos;
    wire [15:0] sig_n = (first ? 16'd0 : sig_acc) + dsig;

    wire [15:0] rem_sh = {rem[14:0], dvd[dbit]};
    assign cent_out_TDATA = {c_cnt, c_sig, c_pos};

    always @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            bcnt <= 0; carry <= 0; cnt <= 0; pos_acc <= 0; sig_acc <= 0;
            integ_out_TDATA <= 0; integ_out_TVALID <= 0; cent_out_TVALID <= 0;
            dividing <= 0; dbit <= 0; dvd <= 0; dvs <= 0; rem <= 0; quo <= 0;
            c_pos <= 0; c_sig <= 0; c_cnt <= 0;
        end else begin
            if (integ_out_TVALID & integ_out_TREADY) integ_out_TVALID <= 1'b0;
            if (cent_out_TVALID & cent_out_TREADY) cent_out_TVALID <= 1'b0;
            if (take) begin
                integ_out_TDATA <= merged_integrals_TDATA;
                integ_out_TVALID <= 1'b1;
                if (use_beat) begin
                    cnt <= cnt_n; pos_acc <= pos_n; sig_acc <= sig_n; carry <= nz[15];
                end
                if (bcnt == 5'd19) begin
                    bcnt <= 0;
                    c_cnt <= cnt_n;
                    if (cnt_n != 0) begin
                        dividing <= 1'b1; dbit <= 5'd15; dvd <= pos_n; dvs <= sig_n; rem <= 0; quo <= 0;
                        c_sig <= sig_n;
                    end else begin
                        c_pos <= 0; c_sig <= 0; cent_out_TVALID <= 1'b1;
                    end
                end else bcnt <= bcnt + 1;
            end
            if (dividing) begin
                if (rem_sh >= dvs) begin rem <= rem_sh - dvs; quo[dbit] <= 1'b1; end
                else rem <= rem_sh;
                if (dbit == 0) begin
                    dividing <= 1'b0; cent_out_TVALID <= 1'b1;
                    c_pos <= {quo[15:1], (rem_sh >= dvs)};
                end else dbit <= dbit - 1;
            end
        end
    end
endmodule
