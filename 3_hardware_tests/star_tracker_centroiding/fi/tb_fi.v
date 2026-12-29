// Fault-injection campaign on module "cg".
// KIND 0: flip one random flip-flop for one clock edge.
// KIND 1: flip one random LUT truth-table bit and leave it flipped.
// KIND 2: flip one random register bit inside a DSP block; it stays until the register is loaded again.
// Every run: reset, two stars PERIOD clocks apart, fault at a random clock of the first period.
// Outcome: 0 masked, 1 wrong position (or one output too many), 2 position missing (hang).
// PERIOD = 70: the clustering stage in front needs at least 70 clocks per star (Panousopoulos et al. 2024).
// Signals to probe: pix_empty_n, pix_read, cent_write, cent_din, ff_on, cfg_on, dsp_on, fi_id, fi_reg, fi_bit, no, bad
`timescale 1ns/1ps
module tb_fi;
    parameter integer KIND = 0;
    parameter integer N_EXP = 5000;
    parameter integer SEED = 1;
    parameter integer PERIOD = 70;
    localparam E = 2000, K = 2, RUN = K * PERIOD + 30;
    reg ap_clk = 0, ap_rst = 0, ap_start = 0, empty_n = 0; reg [15:0] dout = 0;
    wire ap_done, ap_idle, ap_ready, rd, wr; wire [13:0] y;
    reg ff_on = 0, cfg_on = 0, dsp_on = 0; integer fi_id = -1, fi_bit = 0, fi_reg = 0;
    cg dut (.ap_clk(ap_clk), .ap_rst(ap_rst), .ap_start(ap_start), .ap_done(ap_done), .ap_idle(ap_idle), .ap_ready(ap_ready),
            .pix_dout(dout), .pix_empty_n(empty_n), .pix_read(rd), .cent_din(y), .cent_full_n(1'b1), .cent_write(wr));
    always #5 ap_clk = ~ap_clk;

    reg [15:0] w [0:39887], gold [0:2*E-1]; reg [31:0] sz [0:E-1];
    integer tl [0:499999]; reg [7:0] tb [0:499999];
    integer di [0:4095], dr [0:4095], dw [0:4095];
    integer f, r, i, nff, nbit, ndsp, dspbits, e, base, q, qe, no, bad, late, cyc, icyc, outcome, fo, pick;
    integer cnt [0:2];
    reg a_rd;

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
        @(negedge ap_clk); ap_rst = 1; ap_start = 0; ff_on = 0; cfg_on = 0; dsp_on = 0; empty_n = 0; dout = 0;
        repeat (8) @(negedge ap_clk);
        ap_rst = 0; ap_start = 1;
        q = sz[base][31:16]; no = 0; bad = 0; late = 0;
        for (cyc = 0; cyc < RUN; cyc = cyc + 1) begin
            i = (cyc < PERIOD) ? base : base + 1;                 // stars that have arrived so far
            qe = sz[i][31:16] + sz[i][15:0];
            empty_n = (q < qe); dout = empty_n ? w[q] : 16'd0;
            ff_on  = (KIND == 0) && (cyc == inj);
            cfg_on = (KIND == 1) && (inj >= 0) && (cyc >= inj);
            dsp_on = (KIND == 2) && (cyc == inj);
            #4;
            if (wr) begin
                if (no >= 2 * K) begin bad = bad + 1; late = 1; end
                else if (y !== gold[2 * base + no][13:0]) begin bad = bad + 1; if (no >= 2) late = 1; end
                no = no + 1;
            end
            a_rd = rd & empty_n;
            @(negedge ap_clk);
            if (a_rd) q = q + 1;
        end
        ff_on = 0; cfg_on = 0; dsp_on = 0;
        if (no < 2 * K) late = 1;
        outcome = (no < 2 * K) ? 2 : (bad > 0) ? 1 : 0;
    end
    endtask

    initial begin
        $readmemh("stream.txt", w); $readmemh("sizes.txt", sz); $readmemh("golden.txt", gold);
        f = $fopen("counts.txt", "r"); r = $fscanf(f, "%d %d %d", nff, nbit, dspbits); $fclose(f);
        ndsp = 0;
        if (KIND == 1) begin
            f = $fopen("targets.txt", "r");
            for (i = 0; i < nbit; i = i + 1) r = $fscanf(f, "%d %d", tl[i], tb[i]);
            $fclose(f);
        end
        if (KIND == 2) begin
            if (dspbits == 0) begin $display("No DSP registers in this version, nothing to do"); $finish; end
            f = $fopen("dsps.txt", "r"); r = 3;
            while (r == 3) begin r = $fscanf(f, "%d %d %d", di[ndsp], dr[ndsp], dw[ndsp]); if (r == 3) ndsp = ndsp + 1; end
            $fclose(f);
        end
        x = 32'h9E3779B9 ^ (SEED * 32'd7919 + KIND); cnt[0] = 0; cnt[1] = 0; cnt[2] = 0;
        #200;
        for (base = 0; base < 100; base = base + 2) begin
            run_one(-1);
            if (outcome != 0) begin
                $display("ABORT: run without a fault failed (outcome %0d, %0d of %0d results, %0d wrong)", outcome, no, 2 * K, bad);
                $finish;
            end
        end
        $display("50 runs without a fault: OK");
        if (KIND == 0) begin $display("Target: %0d flip-flops", nff); fo = $fopen("results_ff.csv", "w"); end
        if (KIND == 1) begin $display("Target: %0d LUT configuration bits", nbit); fo = $fopen("results_cfg.csv", "w"); end
        if (KIND == 2) begin $display("Target: %0d DSP register bits", dspbits); fo = $fopen("results_dsp.csv", "w"); end
        $fdisplay(fo, "run,cell,bit,reg,cycle,event,outcome,bad_outputs,next_event_bad");
        for (e = 0; e < N_EXP; e = e + 1) begin
            base = rnd(E - K + 1); icyc = rnd(PERIOD); fi_reg = 0;
            if (KIND == 2) begin
                pick = rnd(dspbits); i = 0;
                while (pick >= dw[i]) begin pick = pick - dw[i]; i = i + 1; end
                fi_id = di[i]; fi_reg = dr[i]; fi_bit = pick;
            end
            else if (KIND == 1) begin pick = rnd(nbit); fi_id = tl[pick]; fi_bit = tb[pick]; end
            else begin fi_id = rnd(nff); fi_bit = 0; end
            run_one(icyc);
            cnt[outcome] = cnt[outcome] + 1;
            $fdisplay(fo, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d", e, fi_id, fi_bit, fi_reg, icyc, base, outcome, bad, late);
            if ((e + 1) % 500 == 0) begin
                $display("%0d/%0d  masked %0d  wrong %0d  hang %0d", e + 1, N_EXP, cnt[0], cnt[1], cnt[2]);
                base = 0; run_one(-1);                            // nothing may be left over from earlier faults
                if (outcome != 0) begin $display("ABORT: a fault survived the reset"); $finish; end
            end
        end
        $fclose(fo);
        $display("DONE  masked %0d  wrong %0d  hang %0d", cnt[0], cnt[1], cnt[2]);
        $finish;
    end
endmodule
