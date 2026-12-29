// Fault-injection campaign on module "afe".
// KIND 0: flip one random flip-flop for one clock edge.              (netlist)
// KIND 1: flip one random LUT truth-table bit and leave it flipped.  (netlist)
// KIND 2: flip one random bit stored in a RAM; it stays until it is overwritten. (generated Verilog)
// Every run: reset, two events arriving EVENT_CYCLES clocks apart, fault at a random clock of the first.
// The run stops 20 clocks after the last output. Outcome: 0 masked, 1 wrong output, 2 output missing (hang).
// The pedestal, limit and threshold memories are outside the block and never get a fault.
// Signals to probe: ap_start, ap_ready, packet_samples_read, zeroed_integrals_write, zeroed_integrals_din,
//                   ff_on, cfg_on, ram_on, fi_id, fi_bit, fi_addr, no, bad
`timescale 1ns/1ps
module tb_fi;
    parameter integer KIND = 0;
    parameter integer N_EXP = 2000;
    parameter integer SEED = 1;
    parameter integer EVENT_CYCLES = 302;      // interval of the published pipeline (version 5)
    localparam E = 100, K = 2, RUN = (K + 1) * EVENT_CYCLES;   // longest run
    reg ap_clk = 0, ap_rst = 0, ap_start = 0;
    wire ap_ready, ap_done, ap_idle, rd, wr, pce, bce0, bce1, tce;
    reg [255:0] dout = 0, pq = 0; reg empty_n = 0;
    wire [511:0] y; wire [8:0] pa; wire [2:0] ba0, ba1; wire [1:0] ta;
    reg [15:0] bq0 = 0, bq1 = 0; reg [31:0] tq = 0, hdr = 0;
    reg ff_on = 0, cfg_on = 0, ram_on = 0; integer fi_id = -1, fi_bit = 0, fi_addr = 0;
    afe dut (.ap_clk(ap_clk), .ap_rst(ap_rst), .ap_start(ap_start), .ap_done(ap_done), .ap_idle(ap_idle), .ap_ready(ap_ready),
             .packet_samples_dout(dout), .packet_samples_empty_n(empty_n), .packet_samples_read(rd),
             .bank(hdr[31:24]), .starting_sample_number(hdr[23:16]), .base_addr(hdr[15:0]),
             .peds_address0(pa), .peds_ce0(pce), .peds_q0(pq),
             .bounds_address0(ba0), .bounds_ce0(bce0), .bounds_q0(bq0),
             .bounds_address1(ba1), .bounds_ce1(bce1), .bounds_q1(bq1),
             .zero_thresholds_address0(ta), .zero_thresholds_ce0(tce), .zero_thresholds_q0(tq),
             .zeroed_integrals_din(y), .zeroed_integrals_full_n(1'b1), .zeroed_integrals_write(wr));
    always #5 ap_clk = ~ap_clk;

    reg [255:0] smp [0:E*256-1], ped [0:511]; reg [511:0] gold [0:E*4-1];
    reg [31:0] ev [0:E-1], thr [0:3]; reg [15:0] bnd [0:7];
    always @(posedge ap_clk) begin
        if (pce) pq <= ped[pa];
        if (bce0) bq0 <= bnd[ba0];
        if (bce1) bq1 <= bnd[ba1];
        if (tce) tq <= thr[ta];
    end

    integer tl [0:999999]; reg [7:0] tb [0:999999];
    integer rw [0:63], rd_ [0:63];
    integer f, r, i, nff, nbit, nram, rambits, e, base, s, es, no, bad, late, left, cyc, icyc, outcome, fo, pick;
    integer cnt [0:2];
    reg a_rd, a_rdy;

    // own generator (xorshift32): $random(seed) repeats after a few draws in some simulators
    reg [31:0] x;
    function integer rnd(input integer n);
    begin
        x = x ^ (x << 13); x = x ^ (x >> 17); x = x ^ (x << 5);
        rnd = x[30:0] % n;
    end
    endfunction

    task run_one(input integer inj);           // inj = -1: no fault
    begin
        @(negedge ap_clk); ap_rst = 1; ap_start = 0; empty_n = 0; dout = 0; ff_on = 0; cfg_on = 0; ram_on = 0;
        repeat (8) @(negedge ap_clk);
        ap_rst = 0;
        s = 0; es = 0; no = 0; bad = 0; late = 0; left = 20;
        for (cyc = 0; cyc < RUN && left > 0; cyc = cyc + 1) begin
            ap_start = (es < K) && (cyc >= es * EVENT_CYCLES);
            hdr      = (es < K) ? ev[base + es] : 32'd0;          // stable until ap_ready
            empty_n  = (s < K * 256) && (cyc >= (s / 256) * EVENT_CYCLES);
            dout     = empty_n ? smp[base * 256 + s] : 256'd0;
            ff_on  = (KIND == 0) && (cyc == inj);
            cfg_on = (KIND == 1) && (inj >= 0) && (cyc >= inj);
            ram_on = (KIND == 2) && (cyc == inj);
            #4;
            a_rd = rd & empty_n; a_rdy = ap_ready & ap_start;
            if (wr) begin
                if (no >= K * 4) bad = bad + 1;
                else if (y !== gold[base * 4 + no]) begin bad = bad + 1; if (no >= 4) late = 1; end
                no = no + 1;
            end
            if (no >= K * 4) left = left - 1;
            if (a_rd) s = s + 1;
            if (a_rdy) es = es + 1;
            @(negedge ap_clk);
        end
        ff_on = 0; cfg_on = 0; ram_on = 0;
        if (no < K * 4) late = 1;
        outcome = (no < K * 4) ? 2 : (bad > 0) ? 1 : 0;
    end
    endtask

    initial begin
        $readmemh("samples.txt", smp); $readmemh("peds.txt", ped); $readmemh("golden.txt", gold);
        $readmemh("events.txt", ev); $readmemh("bounds.txt", bnd); $readmemh("thr.txt", thr);
        f = $fopen("counts.txt", "r"); r = $fscanf(f, "%d %d %d", nff, nbit, rambits); $fclose(f);
        nram = 0;
        if (KIND == 1) begin
            f = $fopen("targets.txt", "r");
            for (i = 0; i < nbit; i = i + 1) r = $fscanf(f, "%d %d", tl[i], tb[i]);
            $fclose(f);
        end
        if (KIND == 2) begin                                        // words and width of every RAM
            f = $fopen("rams.txt", "r"); r = 2;
            while (r == 2) begin r = $fscanf(f, "%d %d", rd_[nram], rw[nram]); if (r == 2) nram = nram + 1; end
            $fclose(f);
        end
        x = 32'h9E3779B9 ^ (SEED * 32'd7919 + KIND); cnt[0] = 0; cnt[1] = 0; cnt[2] = 0;
        #200;
        for (base = 0; base < 40; base = base + 2) begin
            run_one(-1);
            if (outcome != 0) begin
                $display("ABORT: run without a fault failed (outcome %0d, %0d of %0d outputs, %0d wrong)", outcome, no, K * 4, bad);
                $finish;
            end
        end
        $display("20 runs without a fault: OK");
        if (KIND == 0) begin $display("Target: %0d flip-flops", nff); fo = $fopen("results_ff.csv", "w"); end
        if (KIND == 1) begin $display("Target: %0d LUT configuration bits", nbit); fo = $fopen("results_cfg.csv", "w"); end
        if (KIND == 2) begin $display("Target: %0d RAM bits", rambits); fo = $fopen("results_ram.csv", "w"); end
        $fdisplay(fo, "run,cell,bit,word,cycle,event,outcome,bad_outputs,next_event_bad");
        for (e = 0; e < N_EXP; e = e + 1) begin
            base = rnd(E - K + 1); icyc = rnd(EVENT_CYCLES); fi_addr = 0;
            if (KIND == 2) begin
                pick = rnd(rambits); fi_id = 0;
                while (pick >= rd_[fi_id] * rw[fi_id]) begin pick = pick - rd_[fi_id] * rw[fi_id]; fi_id = fi_id + 1; end
                fi_addr = pick / rw[fi_id]; fi_bit = pick % rw[fi_id];
            end
            else if (KIND == 1) begin pick = rnd(nbit); fi_id = tl[pick]; fi_bit = tb[pick]; end
            else begin fi_id = rnd(nff); fi_bit = 0; end
            run_one(icyc);
            cnt[outcome] = cnt[outcome] + 1;
            $fdisplay(fo, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d", e, fi_id, fi_bit, fi_addr, icyc, base, outcome, bad, late);
            if ((e + 1) % 250 == 0)
                $display("%0d/%0d  masked %0d  wrong %0d  hang %0d", e + 1, N_EXP, cnt[0], cnt[1], cnt[2]);
        end
        $fclose(fo);
        $display("DONE  masked %0d  wrong %0d  hang %0d", cnt[0], cnt[1], cnt[2]);
        $finish;
    end
endmodule
