// Functional test, for the HDL version or for the Verilog that Vitis generates (same ports).
// 100 events at full speed, then with random input gaps and output stalls. Prints latency and interval.
// Signals to probe: ap_start, ap_ready, packet_samples_empty_n/read, zeroed_integrals_full_n/write, eo, err
`timescale 1ns/1ps
module tb_afe;
    localparam E = 100;
    reg ap_clk = 0, ap_rst = 0, ap_start = 0;
    wire ap_ready, ap_done, ap_idle, rd, wr, pce, bce0, bce1, tce;
    reg [255:0] dout = 0, pq = 0; reg empty_n = 0, full_n = 0;
    wire [511:0] y; wire [8:0] pa; wire [2:0] ba0, ba1; wire [1:0] ta;
    reg [15:0] bq0 = 0, bq1 = 0; reg [31:0] tq = 0, hdr = 0;
    afe dut (.ap_clk(ap_clk), .ap_rst(ap_rst), .ap_start(ap_start), .ap_done(ap_done), .ap_idle(ap_idle), .ap_ready(ap_ready),
             .packet_samples_dout(dout), .packet_samples_empty_n(empty_n), .packet_samples_read(rd),
             .bank(hdr[31:24]), .starting_sample_number(hdr[23:16]), .base_addr(hdr[15:0]),
             .peds_address0(pa), .peds_ce0(pce), .peds_q0(pq),
             .bounds_address0(ba0), .bounds_ce0(bce0), .bounds_q0(bq0),
             .bounds_address1(ba1), .bounds_ce1(bce1), .bounds_q1(bq1),
             .zero_thresholds_address0(ta), .zero_thresholds_ce0(tce), .zero_thresholds_q0(tq),
             .zeroed_integrals_din(y), .zeroed_integrals_full_n(full_n), .zeroed_integrals_write(wr));
    always #5 ap_clk = ~ap_clk;
    reg [255:0] smp [0:E*256-1], ped [0:511]; reg [511:0] gold [0:E*4-1];
    reg [31:0] ev [0:E-1], thr [0:3]; reg [15:0] bnd [0:7];
    always @(posedge ap_clk) begin
        if (pce) pq <= ped[pa];
        if (bce0) bq0 <= bnd[ba0];
        if (bce1) bq1 <= bnd[ba1];
        if (tce) tq <= thr[ta];
    end
    integer t0 [0:E-1]; integer ph, pct, s, es, no, err, cyc, lat, tl, iv, total = 0;
    reg a_rd, a_rdy, a_wr; reg [511:0] y1;
    initial begin
        $readmemh("samples.txt", smp); $readmemh("peds.txt", ped); $readmemh("golden.txt", gold);
        $readmemh("events.txt", ev); $readmemh("bounds.txt", bnd); $readmemh("thr.txt", thr);
        for (ph = 0; ph < 2; ph = ph + 1) begin
            pct = ph * 30; @(negedge ap_clk); ap_rst = 1; ap_start = 0; empty_n = 0; full_n = 0;
            s = 0; es = 0; no = 0; err = 0; cyc = 0; lat = 0; tl = 0; iv = 0;
            repeat (20) @(negedge ap_clk);
            ap_rst = 0;
            while (no < E * 4 && cyc < 200000) begin
                ap_start = es < E; hdr = es < E ? ev[es] : 32'd0;
                if (!empty_n || a_rd) empty_n = (s < E * 256) && ($urandom % 100 >= pct);
                dout = empty_n ? smp[s] : 256'bx; full_n = $urandom % 100 >= pct;
                #4 a_rd = rd & empty_n; a_rdy = ap_ready & ap_start; a_wr = wr; y1 = y;
                if (a_rd && s % 256 == 0) t0[s / 256] = cyc;
                if (a_rd) s = s + 1;
                if (a_rdy) es = es + 1;
                if (a_wr && full_n) begin
                    if (y1 !== gold[no]) err = err + 1;
                    if (no % 4 == 3) begin
                        if (cyc - t0[no / 4] > lat) lat = cyc - t0[no / 4];
                        if (no > 3 && cyc - tl > iv) iv = cyc - tl;
                        tl = cyc;
                    end
                    no = no + 1;
                end
                cyc = cyc + 1; @(negedge ap_clk);
            end
            $display("%0s: %0s  %0d outputs, %0d errors, first sample to last output %0d cycles, longest interval %0d",
                     ph ? "random gaps and stalls" : "full speed", (err == 0 && no == E * 4) ? "PASS" : "FAIL", no, err, lat, iv);
            if (err != 0 || no != E * 4) total = total + 1;
        end
        $display(total == 0 ? "ALL PASS" : "FAILED");
        $finish;
    end
endmodule
