// Fault-injection campaign on a post-synthesis netlist of module "afe".
// Each experiment: reset, stream the first K events with random back-pressure,
// flip one random flip-flop at one random cycle, compare every output beat with golden.
// Outcome: 0 masked, 1 SDC (wrong integral), 2 hang (outputs stop).
// The pedestal, bounds and threshold memories are outside the block (testbench models).
`timescale 1ns/1ps
module tb_fi;
    parameter integer N_EXP = 2000;
    parameter integer K = 2;            // events per experiment
    parameter integer STALL_PCT = 20;
    parameter integer SEED = 1;
    localparam NB = K * 257, NO = K * 4;

    reg ap_clk = 0, ap_rst_n = 0, ap_start = 1;
    wire ap_done, ap_idle, ap_ready;
    reg  [255:0] pkt_in_TDATA = 0; reg pkt_in_TVALID = 0; wire pkt_in_TREADY;
    wire [8:0] peds_address0; wire peds_ce0; reg [255:0] peds_q0 = 0;
    wire [2:0] bounds_address0; wire bounds_ce0; reg [15:0] bounds_q0 = 0;
    wire [1:0] zero_thresholds_address0; wire zero_thresholds_ce0; reg [31:0] zero_thresholds_q0 = 0;
    wire [511:0] integ_out_TDATA; wire integ_out_TVALID; reg integ_out_TREADY = 0;
    reg fi_fire = 0; integer fi_id = -1;   // read by the FI_* cells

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

    integer f, e, nff, seed, sent, got, err, cyc, tgt, icyc, outcome, fo, tmo, ref_cyc;
    integer cnt [0:2];
    reg acc_in, acc_out; reg [511:0] ydat;

    function integer rnd(input integer n); begin rnd = ($random(seed) & 32'h7fffffff) % n; end endfunction

    task run_one(input integer target, input integer inj_cycle);
    begin
        @(negedge ap_clk); ap_rst_n = 0; pkt_in_TVALID = 0; integ_out_TREADY = 0; fi_fire = 0;
        repeat (4) @(negedge ap_clk);
        ap_rst_n = 1;
        sent = 0; got = 0; err = 0; cyc = 0;
        while (got < NO && cyc < tmo) begin
            pkt_in_TVALID    = (sent < NB);
            pkt_in_TDATA     = (sent < NB) ? pk[sent] : 256'd0;
            integ_out_TREADY = rnd(100) >= STALL_PCT;
            fi_fire = (cyc == inj_cycle); fi_id = target;
            #4;
            acc_in  = pkt_in_TVALID & pkt_in_TREADY;
            acc_out = integ_out_TVALID & integ_out_TREADY;
            ydat    = integ_out_TDATA;
            @(posedge ap_clk);
            if (acc_in) sent = sent + 1;
            if (acc_out) begin
                if (ydat !== gold[got]) err = err + 1;
                got = got + 1;
            end
            cyc = cyc + 1;
            @(negedge ap_clk);
        end
        fi_fire = 0;
        outcome = (got < NO) ? 2 : (err > 0) ? 1 : 0;
    end
    endtask

    initial begin
        $readmemh("packets.txt", pk); $readmemh("golden.txt", gold);
        $readmemh("peds.txt", peds); $readmemh("bounds.txt", bnds); $readmemh("thr.txt", thrs);
        f = $fopen("nff.txt", "r"); e = $fscanf(f, "%d", nff); $fclose(f);
        seed = SEED; cnt[0] = 0; cnt[1] = 0; cnt[2] = 0;
        tmo = 100000;
        #200;

        run_one(-1, -1);                       // fault-free reference run, sets the timeout
        if (outcome != 0) begin
            $display("ABORT: fault-free run failed (outcome %0d, %0d errors, %0d outputs)", outcome, err, got);
            $finish;
        end
        ref_cyc = cyc; tmo = 3 * cyc + 100;
        $display("Fault-free run OK in %0d cycles. %0d flip-flops, %0d experiments.", cyc, nff, N_EXP);

        fo = $fopen("results.csv", "w");
        $fdisplay(fo, "exp,ff_id,cycle,outcome,errors");
        for (e = 0; e < N_EXP; e = e + 1) begin
            tgt = rnd(nff); icyc = 1 + rnd(ref_cyc);
            run_one(tgt, icyc);
            cnt[outcome] = cnt[outcome] + 1;
            $fdisplay(fo, "%0d,%0d,%0d,%0d,%0d", e, tgt, icyc, outcome, err);
            if ((e + 1) % 250 == 0)
                $display("%0d/%0d  masked %0d  SDC %0d  hang %0d", e + 1, N_EXP, cnt[0], cnt[1], cnt[2]);
        end
        $fclose(fo);
        $display("DONE masked %0d  SDC %0d  hang %0d  (results.csv)", cnt[0], cnt[1], cnt[2]);
        $finish;
    end
endmodule
