// Shared functional testbench for hdl/afe.v or the RTL exported by Vitis HLS (top "afe").
// Models the three ap_memory ports (1-cycle read latency), random input gaps and
// random output back-pressure. ap_start is held high (free-running, one event after another).
`timescale 1ns/1ps
module tb_afe;
    parameter NE = 64;             // events
    parameter GAP_PCT = 10, STALL_PCT = 20;
    localparam NB = NE * 257, NO = NE * 4;
    reg ap_clk = 0, ap_rst_n = 0, ap_start = 1;
    wire ap_done, ap_idle, ap_ready;
    reg  [255:0] pkt_in_TDATA = 0; reg pkt_in_TVALID = 0; wire pkt_in_TREADY;
    wire [8:0] peds_address0; wire peds_ce0; reg [255:0] peds_q0 = 0;
    wire [2:0] bounds_address0; wire bounds_ce0; reg [15:0] bounds_q0 = 0;
    wire [1:0] zero_thresholds_address0; wire zero_thresholds_ce0; reg [31:0] zero_thresholds_q0 = 0;
    wire [511:0] integ_out_TDATA; wire integ_out_TVALID; reg integ_out_TREADY = 0;

    afe dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n), .ap_start(ap_start), .ap_done(ap_done), .ap_idle(ap_idle), .ap_ready(ap_ready),
             .pkt_in_TDATA(pkt_in_TDATA), .pkt_in_TVALID(pkt_in_TVALID), .pkt_in_TREADY(pkt_in_TREADY),
             .peds_address0(peds_address0), .peds_ce0(peds_ce0), .peds_q0(peds_q0),
             .bounds_address0(bounds_address0), .bounds_ce0(bounds_ce0), .bounds_q0(bounds_q0),
             .zero_thresholds_address0(zero_thresholds_address0), .zero_thresholds_ce0(zero_thresholds_ce0),
             .zero_thresholds_q0(zero_thresholds_q0),
             .integ_out_TDATA(integ_out_TDATA), .integ_out_TVALID(integ_out_TVALID), .integ_out_TREADY(integ_out_TREADY));

    always #5 ap_clk = ~ap_clk;

    reg [255:0] pk [0:NB-1]; reg [511:0] gold [0:NO-1];
    reg [255:0] peds [0:511]; reg [15:0] bnds [0:7]; reg [31:0] thrs [0:3];
    always @(posedge ap_clk) begin
        if (peds_ce0) peds_q0 <= peds[peds_address0];
        if (bounds_ce0) bounds_q0 <= bnds[bounds_address0];
        if (zero_thresholds_ce0) zero_thresholds_q0 <= thrs[zero_thresholds_address0];
    end

    integer sent = 0, got = 0, err = 0, cyc = 0, first = -1;
    initial begin
        $readmemh("packets.txt", pk); $readmemh("golden.txt", gold);
        $readmemh("peds.txt", peds); $readmemh("bounds.txt", bnds); $readmemh("thr.txt", thrs);
        $dumpfile("tb_afe.vcd"); $dumpvars(1, tb_afe);
        repeat (5) @(posedge ap_clk);
        ap_rst_n <= 1;
    end

    always @(posedge ap_clk) if (ap_rst_n) begin
        cyc <= cyc + 1;
        if (pkt_in_TVALID && pkt_in_TREADY) sent = sent + 1;
        if (!pkt_in_TVALID || pkt_in_TREADY) begin
            pkt_in_TVALID <= (sent < NB) && (($urandom % 100) >= GAP_PCT);
            pkt_in_TDATA  <= (sent < NB) ? pk[sent] : 256'd0;
        end
        if (integ_out_TVALID && integ_out_TREADY) begin
            if (first < 0) first = cyc;
            if (integ_out_TDATA !== gold[got]) begin
                if (err < 5) $display("output beat %0d (event %0d, integral %0d) mismatch", got, got / 4, got % 4);
                err = err + 1;
            end
            got = got + 1;
        end
        integ_out_TREADY <= ($urandom % 100) >= STALL_PCT;
        if (got == NO) begin
            $display("%s: %0d events, %0d errors, %0d cycles (%0d per event), first output at cycle %0d",
                     err ? "FAIL" : "PASS", NE, err, cyc, cyc / NE, first);
            $finish;
        end
        if (cyc > 20 * NB) begin $display("TIMEOUT: %0d of %0d output beats", got, NO); $finish; end
    end
endmodule
