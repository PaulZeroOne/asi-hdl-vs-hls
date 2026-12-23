// One ADAPT ALPHA front end, hand-written RTL twin of the published HLS kernel.
// Same ports, stream format and arithmetic: pedestal subtraction, four windowed
// integrals (window = [start, end] relative to the trigger, wrapping the 256-sample
// ring), zero suppression. Instead of prefix sums it keeps 4 x 16 running
// accumulators and adds each sample to the windows that contain it (same result).
// Per event: header beat, 9 config cycles, 1 setup cycle, 256 samples (1 per clock),
// 2 drain cycles, 4 output beats.
`timescale 1ns/1ps
module afe (
    input  wire         ap_clk,
    input  wire         ap_rst_n,
    input  wire         ap_start,
    output reg          ap_done,
    output wire         ap_idle,
    output reg          ap_ready,
    input  wire [255:0] pkt_in_TDATA,
    input  wire         pkt_in_TVALID,
    output wire         pkt_in_TREADY,
    output wire [8:0]   peds_address0,
    output wire         peds_ce0,
    input  wire [255:0] peds_q0,
    output wire [2:0]   bounds_address0,
    output wire         bounds_ce0,
    input  wire [15:0]  bounds_q0,
    output wire [1:0]   zero_thresholds_address0,
    output wire         zero_thresholds_ce0,
    input  wire [31:0]  zero_thresholds_q0,
    output wire [511:0] integ_out_TDATA,
    output wire         integ_out_TVALID,
    input  wire         integ_out_TREADY
);
    localparam NC = 16, NI = 4;
    localparam S_HDR = 3'd0, S_CFG = 3'd1, S_PREP = 3'd2, S_SMP = 3'd3, S_DRAIN = 3'd4, S_OUT = 3'd5;

    reg  [2:0]  state;
    reg         bank;
    reg  [7:0]  ssn, base;
    reg  [3:0]  k;                          // config / drain counter
    reg  [8:0]  scnt;                       // next sample to accept (0..256)
    reg  [1:0]  oidx;
    reg  signed [15:0] bnd [0:2*NI-1];
    reg  signed [31:0] thr [0:NI-1];
    reg  signed [15:0] wstart [0:NI-1], wend [0:NI-1];

    // pipeline: stage 1 = sample latched (pedestal arrives next cycle), stage 2 = differences
    reg         v1, v2;
    reg  [7:0]  s1, s2;
    reg  [255:0] smp1;
    reg  signed [16:0] diff [0:NC-1];
    reg  signed [31:0] acc [0:NI*NC-1];

    wire take = pkt_in_TVALID & pkt_in_TREADY;
    assign pkt_in_TREADY = ap_rst_n & ((state == S_HDR & ap_start) | (state == S_SMP & scnt < 9'd256));
    assign ap_idle = (state == S_HDR);

    assign peds_address0 = {bank, ssn + scnt[7:0]};      // bank*256 + (ssn + s) mod 256
    assign peds_ce0      = (state == S_SMP);
    assign bounds_address0          = k[2:0];
    assign bounds_ce0               = (state == S_CFG) & (k < 8);
    assign zero_thresholds_address0 = k[1:0];
    assign zero_thresholds_ce0      = (state == S_CFG) & (k < 4);

    // window membership of a sample position for integral i
    function inwin(input integer i, input [7:0] s);
        reg signed [15:0] sv;
        begin
            sv = {8'b0, s};
            inwin = (wend[i] < wstart[i]) ? (sv >= wstart[i] || sv <= wend[i])
                                          : (sv >= wstart[i] && sv <= wend[i]);
        end
    endfunction

    // zero-suppressed output beat
    genvar gc;
    generate for (gc = 0; gc < NC; gc = gc + 1) begin : g_out
        wire signed [31:0] a = acc[oidx * NC + gc];
        assign integ_out_TDATA[32*gc +: 32] = (a < thr[oidx]) ? 32'sd0 : a;
    end endgenerate
    assign integ_out_TVALID = (state == S_OUT);

    integer i, c;
    reg signed [15:0] st, en;
    always @(posedge ap_clk) begin
        ap_done <= 1'b0; ap_ready <= 1'b0;
        if (!ap_rst_n) begin
            state <= S_HDR; bank <= 0; ssn <= 0; base <= 0; k <= 0; scnt <= 0; oidx <= 0;
            v1 <= 0; v2 <= 0; s1 <= 0; s2 <= 0; smp1 <= 0;
            for (i = 0; i < 2*NI; i = i + 1) bnd[i] <= 0;
            for (i = 0; i < NI; i = i + 1) begin thr[i] <= 0; wstart[i] <= 0; wend[i] <= 0; end
            for (c = 0; c < NC; c = c + 1) diff[c] <= 0;
            for (i = 0; i < NI*NC; i = i + 1) acc[i] <= 0;
        end else begin
            // ---- sample pipeline (runs in S_SMP and S_DRAIN)
            v1 <= (state == S_SMP) & take;
            if ((state == S_SMP) & take) begin smp1 <= pkt_in_TDATA; s1 <= scnt[7:0]; end
            v2 <= v1; s2 <= s1;
            if (v1) for (c = 0; c < NC; c = c + 1)
                diff[c] <= $signed({1'b0, smp1[16*c +: 16]}) - $signed({1'b0, peds_q0[16*c +: 16]});
            if (v2) for (i = 0; i < NI; i = i + 1)
                if (inwin(i, s2)) for (c = 0; c < NC; c = c + 1)
                    acc[i*NC + c] <= acc[i*NC + c] + diff[c];

            case (state)
            S_HDR: if (take) begin
                       bank <= pkt_in_TDATA[0];
                       ssn  <= pkt_in_TDATA[23:16];
                       base <= pkt_in_TDATA[39:32] - pkt_in_TDATA[23:16];   // (fine - ssn) mod 256
                       for (i = 0; i < NI*NC; i = i + 1) acc[i] <= 0;
                       k <= 0; ap_ready <= 1'b1;
                       state <= S_CFG;
                   end
            S_CFG: begin                                   // reads issued at k, data back at k+1
                       if (k >= 1 && k <= 8) bnd[k-1] <= bounds_q0;
                       if (k >= 1 && k <= 4) thr[k-1] <= zero_thresholds_q0;
                       if (k == 8) state <= S_PREP; else k <= k + 1;
                   end
            S_PREP: begin
                       for (i = 0; i < NI; i = i + 1) begin
                           st = bnd[2*i] + $signed({8'b0, base});
                           en = bnd[2*i+1] + $signed({8'b0, base});
                           wstart[i] <= (st < 0) ? st + 16'sd256 : st;
                           wend[i]   <= (en >= 16'sd256) ? en - 16'sd256 : en;
                       end
                       scnt <= 0;
                       state <= S_SMP;
                   end
            S_SMP: if (take) begin
                       scnt <= scnt + 1;
                       if (scnt == 9'd255) begin k <= 0; state <= S_DRAIN; end
                   end
            S_DRAIN: if (!v1 && !v2) begin oidx <= 0; state <= S_OUT; end
            S_OUT: if (integ_out_TREADY) begin
                       if (oidx == NI - 1) begin ap_done <= 1'b1; state <= S_HDR; end
                       oidx <= oidx + 1;
                   end
            default: state <= S_HDR;
            endcase
        end
    end
endmodule
