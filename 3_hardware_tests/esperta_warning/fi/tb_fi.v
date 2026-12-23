// Fault-injection campaign on a post-synthesis netlist of module "esperta".
// Each experiment: reset, stream K flares with random back-pressure, flip one random
// flip-flop at one random cycle, compare every warning mask with golden.
// Outcome: 0 masked, 1 SDC (wrong warning), 2 hang.
`timescale 1ns/1ps
module tb_fi;
    parameter integer N_EXP = 2000;
    parameter integer K = 16;           // flares per experiment
    parameter integer STALL_PCT = 20;
    parameter integer SEED = 1;
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [127:0] flare_in_TDATA = 0; reg flare_in_TVALID = 0; wire flare_in_TREADY;
    wire [7:0] warn_out_TDATA; wire warn_out_TVALID; reg warn_out_TREADY = 0;
    reg fi_fire = 0; integer fi_id = -1;
    esperta dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
                 .flare_in_TDATA(flare_in_TDATA), .flare_in_TVALID(flare_in_TVALID), .flare_in_TREADY(flare_in_TREADY),
                 .warn_out_TDATA(warn_out_TDATA), .warn_out_TVALID(warn_out_TVALID), .warn_out_TREADY(warn_out_TREADY));
    always #5 ap_clk = ~ap_clk;
    reg [127:0] fl [0:K-1]; reg [7:0] gold [0:K-1];
    integer f, e, nff, seed, sent, got, err, cyc, tgt, icyc, outcome, fo, tmo, ref_cyc;
    integer cnt [0:2];
    reg acc_in, acc_out; reg [7:0] ydat;
    function integer rnd(input integer n); begin rnd = ($random(seed) & 32'h7fffffff) % n; end endfunction
    task run_one(input integer target, input integer inj_cycle);
    begin
        @(negedge ap_clk); ap_rst_n = 0; flare_in_TVALID = 0; warn_out_TREADY = 0; fi_fire = 0;
        repeat (4) @(negedge ap_clk);
        ap_rst_n = 1;
        sent = 0; got = 0; err = 0; cyc = 0;
        while (got < K && cyc < tmo) begin
            flare_in_TVALID = 1'b1;     // zeros after the K flares, so HLS pipelines drain
            flare_in_TDATA  = (sent < K) ? fl[sent] : 128'd0;
            warn_out_TREADY = rnd(100) >= STALL_PCT;
            fi_fire = (cyc == inj_cycle); fi_id = target;
            #4;
            acc_in  = flare_in_TVALID & flare_in_TREADY;
            acc_out = warn_out_TVALID & warn_out_TREADY;
            ydat    = warn_out_TDATA;
            @(posedge ap_clk);
            if (acc_in) sent = sent + 1;
            if (acc_out) begin
                if (ydat[5:0] !== gold[got][5:0]) err = err + 1;
                got = got + 1;
            end
            cyc = cyc + 1;
            @(negedge ap_clk);
        end
        fi_fire = 0;
        outcome = (got < K) ? 2 : (err > 0) ? 1 : 0;
    end
    endtask
    initial begin
        $readmemh("flares.txt", fl); $readmemh("golden.txt", gold);
        f = $fopen("nff.txt", "r"); e = $fscanf(f, "%d", nff); $fclose(f);
        seed = SEED; cnt[0] = 0; cnt[1] = 0; cnt[2] = 0; tmo = 100000;
        #200;
        run_one(-1, -1);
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
