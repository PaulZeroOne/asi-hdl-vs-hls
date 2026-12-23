// Fault-injection campaign on a post-synthesis netlist of module "isl".
// Each experiment: reset, stream K events (20 beats each) with random back-pressure on both
// outputs, flip one random flip-flop at one random cycle, compare every integral beat and
// every centroid with golden. Outcome: 0 masked, 1 SDC, 2 hang.
`timescale 1ns/1ps
module tb_fi;
    parameter integer N_EXP = 2000;
    parameter integer K = 4;
    parameter integer STALL_PCT = 20;
    parameter integer SEED = 1;
    localparam NB = K * 20;
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [511:0] merged_integrals_TDATA = 0; reg merged_integrals_TVALID = 0; wire merged_integrals_TREADY;
    wire [511:0] integ_out_TDATA; wire integ_out_TVALID; reg integ_out_TREADY = 0;
    wire [47:0] cent_out_TDATA; wire cent_out_TVALID; reg cent_out_TREADY = 0;
    reg fi_fire = 0; integer fi_id = -1;
    isl dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
             .merged_integrals_TDATA(merged_integrals_TDATA), .merged_integrals_TVALID(merged_integrals_TVALID),
             .merged_integrals_TREADY(merged_integrals_TREADY),
             .integ_out_TDATA(integ_out_TDATA), .integ_out_TVALID(integ_out_TVALID), .integ_out_TREADY(integ_out_TREADY),
             .cent_out_TDATA(cent_out_TDATA), .cent_out_TVALID(cent_out_TVALID), .cent_out_TREADY(cent_out_TREADY));
    always #5 ap_clk = ~ap_clk;
    reg [511:0] din [0:NB-1]; reg [511:0] gi [0:NB-1]; reg [47:0] gc [0:K-1];
    integer f, e, nff, seed, sent, goti, gotc, err, cyc, tgt, icyc, outcome, fo, tmo, ref_cyc;
    integer cnt [0:2];
    reg acc_in, acc_i, acc_c; reg [511:0] yi; reg [47:0] yc;
    function integer rnd(input integer n); begin rnd = ($random(seed) & 32'h7fffffff) % n; end endfunction
    task run_one(input integer target, input integer inj_cycle);
    begin
        @(negedge ap_clk); ap_rst_n = 0; merged_integrals_TVALID = 0; integ_out_TREADY = 0; cent_out_TREADY = 0; fi_fire = 0;
        repeat (4) @(negedge ap_clk);
        ap_rst_n = 1;
        sent = 0; goti = 0; gotc = 0; err = 0; cyc = 0;
        while ((goti < NB || gotc < K) && cyc < tmo) begin
            merged_integrals_TVALID = (sent < NB);
            merged_integrals_TDATA  = (sent < NB) ? din[sent] : 512'd0;
            integ_out_TREADY = rnd(100) >= STALL_PCT;
            cent_out_TREADY  = rnd(100) >= STALL_PCT;
            fi_fire = (cyc == inj_cycle); fi_id = target;
            #4;
            acc_in = merged_integrals_TVALID & merged_integrals_TREADY;
            acc_i  = integ_out_TVALID & integ_out_TREADY;  yi = integ_out_TDATA;
            acc_c  = cent_out_TVALID & cent_out_TREADY;    yc = cent_out_TDATA;
            @(posedge ap_clk);
            if (acc_in) sent = sent + 1;
            if (acc_i) begin if (goti >= NB || yi !== gi[goti]) err = err + 1; goti = goti + 1; end
            if (acc_c) begin if (gotc >= K || yc !== gc[gotc]) err = err + 1; gotc = gotc + 1; end
            cyc = cyc + 1;
            @(negedge ap_clk);
        end
        fi_fire = 0;
        outcome = (goti < NB || gotc < K) ? 2 : (err > 0) ? 1 : 0;
    end
    endtask
    initial begin
        $readmemh("integrals.txt", din); $readmemh("golden_integrals.txt", gi); $readmemh("golden_centroid.txt", gc);
        f = $fopen("nff.txt", "r"); e = $fscanf(f, "%d", nff); $fclose(f);
        seed = SEED; cnt[0] = 0; cnt[1] = 0; cnt[2] = 0; tmo = 100000;
        #200;
        run_one(-1, -1);
        if (outcome != 0) begin
            $display("ABORT: fault-free run failed (outcome %0d, %0d errors, %0d beats, %0d centroids)", outcome, err, goti, gotc);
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
