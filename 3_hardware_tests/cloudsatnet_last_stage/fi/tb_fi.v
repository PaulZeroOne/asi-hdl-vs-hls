// Fault-injection campaign on a post-synthesis netlist of module "cloudtail".
// Each experiment: reset, stream one random tile, flip one random flip-flop at one random
// cycle, compare the two logits with golden.
// Outcome: 0 masked, 1 SDC with the right class, 2 hang, 3 SDC with the wrong class.
`timescale 1ns/1ps
module tb_fi;
    parameter integer N_EXP = 1000;
    parameter integer NT = 64;          // tiles in features.txt
    parameter integer STALL_PCT = 20;
    parameter integer SEED = 1;
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [23:0] feat_in_TDATA = 0; reg feat_in_TVALID = 0; wire feat_in_TREADY;
    wire [63:0] dec_out_TDATA; wire dec_out_TVALID; reg dec_out_TREADY = 0;
    reg fi_fire = 0; integer fi_id = -1;
    cloudtail dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
                   .feat_in_TDATA(feat_in_TDATA), .feat_in_TVALID(feat_in_TVALID), .feat_in_TREADY(feat_in_TREADY),
                   .dec_out_TDATA(dec_out_TDATA), .dec_out_TVALID(dec_out_TVALID), .dec_out_TREADY(dec_out_TREADY));
    always #5 ap_clk = ~ap_clk;
    reg [23:0] ft [0:64*NT-1]; reg [63:0] gold [0:NT-1];
    integer f, e, nff, seed, sent, got, cyc, tgt, icyc, tile, outcome, fo, tmo, ref_cyc;
    integer cnt [0:3];
    reg acc_in, acc_out; reg [63:0] y;
    function integer rnd(input integer n); begin rnd = ($random(seed) & 32'h7fffffff) % n; end endfunction
    function cls(input [63:0] v); cls = $signed(v[63:32]) > $signed(v[31:0]); endfunction
    task run_one(input integer target, input integer inj_cycle, input integer ti);
    begin
        @(negedge ap_clk); ap_rst_n = 0; feat_in_TVALID = 0; dec_out_TREADY = 0; fi_fire = 0;
        repeat (4) @(negedge ap_clk);
        ap_rst_n = 1;
        sent = 0; got = 0; cyc = 0;
        while (got < 1 && cyc < tmo) begin
            feat_in_TVALID = (sent < 64);
            feat_in_TDATA  = (sent < 64) ? ft[64*ti + sent] : 24'd0;
            dec_out_TREADY = rnd(100) >= STALL_PCT;
            fi_fire = (cyc == inj_cycle); fi_id = target;
            #4;
            acc_in  = feat_in_TVALID & feat_in_TREADY;
            acc_out = dec_out_TVALID & dec_out_TREADY;
            if (acc_out) y = dec_out_TDATA;
            @(posedge ap_clk);
            if (acc_in) sent = sent + 1;
            if (acc_out) got = got + 1;
            cyc = cyc + 1;
            @(negedge ap_clk);
        end
        fi_fire = 0;
        outcome = (got < 1) ? 2 : (y === gold[ti]) ? 0 : (cls(y) === cls(gold[ti])) ? 1 : 3;
    end
    endtask
    initial begin
        $readmemh("features.txt", ft); $readmemh("golden.txt", gold);
        f = $fopen("nff.txt", "r"); e = $fscanf(f, "%d", nff); $fclose(f);
        seed = SEED; cnt[0] = 0; cnt[1] = 0; cnt[2] = 0; cnt[3] = 0; tmo = 200000;
        #200;
        run_one(-1, -1, 0);
        if (outcome != 0) begin
            $display("ABORT: fault-free run failed (outcome %0d, got %h, expected %h)", outcome, y, gold[0]);
            $finish;
        end
        ref_cyc = cyc; tmo = 2 * cyc + 100;
        $display("Fault-free run OK in %0d cycles. %0d flip-flops, %0d experiments.", cyc, nff, N_EXP);
        fo = $fopen("results.csv", "w");
        $fdisplay(fo, "exp,ff_id,cycle,outcome,tile");
        for (e = 0; e < N_EXP; e = e + 1) begin
            tgt = rnd(nff); icyc = 1 + rnd(ref_cyc); tile = rnd(NT);
            run_one(tgt, icyc, tile);
            cnt[outcome] = cnt[outcome] + 1;
            $fdisplay(fo, "%0d,%0d,%0d,%0d,%0d", e, tgt, icyc, outcome, tile);
            if ((e + 1) % 50 == 0)
                $display("%0d/%0d  masked %0d  SDC same class %0d  wrong class %0d  hang %0d", e + 1, N_EXP, cnt[0], cnt[1], cnt[3], cnt[2]);
        end
        $fclose(fo);
        $display("DONE masked %0d  SDC same class %0d  wrong class %0d  hang %0d  (results.csv)", cnt[0], cnt[1], cnt[3], cnt[2]);
        $finish;
    end
endmodule
