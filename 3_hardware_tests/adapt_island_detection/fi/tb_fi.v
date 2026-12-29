// Fault-injection campaign on a post-synthesis netlist of module "isl".
// KIND 0: flip one random flip-flop for one clock edge.
// KIND 1: flip one random LUT truth-table bit (configuration memory) and leave it flipped.
// Every run: reset, three consecutive events arriving every EVENT_CYCLES clocks, fault at a random
// clock of the second event. Both versions therefore run for the same time at the same event rate.
// Outcome: 0 masked, 1 wrong output, 2 output missing (hang).
// Signals to probe: merged_integrals_TVALID/TREADY, integ_out_TVALID/TDATA, cent_out_TVALID/TDATA,
//                   ff_on, cfg_on, fi_id, fi_bit, bad_b, bad_c
`timescale 1ns/1ps
module tb_fi;
    parameter integer KIND = 0;
    parameter integer N_EXP = 2000;
    parameter integer SEED = 1;
    parameter integer EVENT_CYCLES = 302;      // interval of the published pipeline (version 5)
    localparam E = 400, K = 3, NB = K * 20, RUN = K * EVENT_CYCLES;
    reg ap_clk = 0, ap_rst_n = 1;
    reg [511:0] din = 0; reg vin = 0; wire rin;
    wire [511:0] yi; wire vi; wire [47:0] yc; wire vc;
    reg ff_on = 0, cfg_on = 0; integer fi_id = -1, fi_bit = 0;
    isl dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
             .merged_integrals_TDATA(din), .merged_integrals_TVALID(vin), .merged_integrals_TREADY(rin),
             .integ_out_TDATA(yi), .integ_out_TVALID(vi), .integ_out_TREADY(1'b1),
             .cent_out_TDATA(yc), .cent_out_TVALID(vc), .cent_out_TREADY(1'b1));
    always #5 ap_clk = ~ap_clk;

    reg [511:0] b [0:E*20-1]; reg [47:0] c [0:E-1];
    integer tl [0:299999], tb [0:299999];
    integer f, r, i, nff, nbit, e, base, s, ei, ec, bad_b, bad_c, late, cyc, icyc, outcome, fo, pick;
    integer cnt [0:2];
    reg acc;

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
        @(negedge ap_clk); ap_rst_n = 0; vin = 0; din = 0; ff_on = 0; cfg_on = 0;
        repeat (8) @(negedge ap_clk);
        ap_rst_n = 1;
        s = 0; ei = 0; ec = 0; bad_b = 0; bad_c = 0; late = 0;
        for (cyc = 0; cyc < RUN; cyc = cyc + 1) begin
            vin = (s < NB) && (cyc >= (s / 20) * EVENT_CYCLES);
            din = vin ? b[base * 20 + s] : 512'd0;
            ff_on  = (KIND == 0) && (cyc == inj);
            cfg_on = (KIND == 1) && (inj >= 0) && (cyc >= inj);
            #4;
            acc = vin & rin;
            if (vi) begin
                if (ei >= NB) bad_b = bad_b + 1;
                else if (yi !== b[base * 20 + ei]) begin bad_b = bad_b + 1; if (ei >= 40) late = 1; end
                ei = ei + 1;
            end
            if (vc) begin
                if (ec >= K) bad_c = bad_c + 1;
                else if (yc !== c[base + ec]) begin bad_c = bad_c + 1; if (ec >= 2) late = 1; end
                ec = ec + 1;
            end
            if (acc) s = s + 1;
            @(negedge ap_clk);
        end
        ff_on = 0; cfg_on = 0;
        if (ei < NB || ec < K) late = 1;
        outcome = (ei < NB || ec < K) ? 2 : (bad_b + bad_c > 0) ? 1 : 0;
    end
    endtask

    initial begin
        $readmemh("beats.txt", b); $readmemh("centroids.txt", c);
        f = $fopen("counts.txt", "r"); r = $fscanf(f, "%d %d", nff, nbit); $fclose(f);
        f = $fopen("targets.txt", "r");
        for (i = 0; i < nbit; i = i + 1) r = $fscanf(f, "%d %d", tl[i], tb[i]);
        $fclose(f);
        x = 32'h9E3779B9 ^ (SEED * 32'd7919 + KIND); cnt[0] = 0; cnt[1] = 0; cnt[2] = 0;
        #200;
        for (base = 0; base < 6; base = base + 3) begin
            run_one(-1);
            if (outcome != 0) begin
                $display("ABORT: run without a fault failed (outcome %0d, %0d beats, %0d centroids, %0d and %0d wrong)", outcome, ei, ec, bad_b, bad_c);
                $finish;
            end
        end
        $display("Run without a fault: OK. Target: %0d %0s.", KIND ? nbit : nff, KIND ? "LUT configuration bits" : "flip-flops");
        if (KIND) fo = $fopen("results_cfg.csv", "w"); else fo = $fopen("results_ff.csv", "w");
        $fdisplay(fo, "run,cell,bit,cycle,event,outcome,bad_beats,bad_centroids,next_event_bad");
        for (e = 0; e < N_EXP; e = e + 1) begin
            base = rnd(E - K + 1); icyc = EVENT_CYCLES + rnd(EVENT_CYCLES);
            if (KIND) begin pick = rnd(nbit); fi_id = tl[pick]; fi_bit = tb[pick]; end
            else begin fi_id = rnd(nff); fi_bit = 0; end
            run_one(icyc);
            cnt[outcome] = cnt[outcome] + 1;
            $fdisplay(fo, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d", e, fi_id, fi_bit, icyc, base, outcome, bad_b, bad_c, late);
            if ((e + 1) % 250 == 0)
                $display("%0d/%0d  masked %0d  wrong %0d  hang %0d", e + 1, N_EXP, cnt[0], cnt[1], cnt[2]);
        end
        $fclose(fo);
        $display("DONE  masked %0d  wrong %0d  hang %0d", cnt[0], cnt[1], cnt[2]);
        $finish;
    end
endmodule
