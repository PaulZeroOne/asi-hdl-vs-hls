// Fault-injection campaign on a post-synthesis netlist of module "cg".
// Each experiment: reset, stream the first K clusters with random back-pressure,
// flip one random flip-flop at one random cycle, compare every centroid with golden.
// Outcome: 0 masked, 1 SDC (wrong centroid), 2 hang (centroids stop).
`timescale 1ns/1ps
module tb_fi;
    parameter integer N_EXP = 2000;
    parameter integer K = 32;           // clusters per experiment
    parameter integer MAXW = 2000;      // words buffered from stream.txt
    parameter integer STALL_PCT = 20;
    parameter integer SEED = 1;

    reg ap_clk = 0, ap_rst_n = 0;
    reg [15:0] pix_in_TDATA = 0; reg pix_in_TVALID = 0; wire pix_in_TREADY;
    wire [31:0] cent_out_TDATA;  wire cent_out_TVALID;  reg cent_out_TREADY = 0;
    reg fi_fire = 0; integer fi_id = -1;   // read by the FI_* cells

    cg dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
            .pix_in_TDATA(pix_in_TDATA), .pix_in_TVALID(pix_in_TVALID), .pix_in_TREADY(pix_in_TREADY),
            .cent_out_TDATA(cent_out_TDATA), .cent_out_TVALID(cent_out_TVALID), .cent_out_TREADY(cent_out_TREADY));

    always #5 ap_clk = ~ap_clk;

    integer w [0:MAXW-1]; integer gold [0:K-1];
    integer f, r, k, c, e, nff, nw, seed, sent, got, err, cyc, tgt, icyc, outcome, fo, tmo;
    integer cnt [0:2];
    reg acc_in, acc_out; reg [31:0] ydat;

    function integer rnd(input integer n); begin rnd = ($random(seed) & 32'h7fffffff) % n; end endfunction

    task run_one(input integer target, input integer inj_cycle);
    begin
        @(negedge ap_clk); ap_rst_n = 0; pix_in_TVALID = 0; cent_out_TREADY = 0; fi_fire = 0;
        repeat (4) @(negedge ap_clk);
        ap_rst_n = 1;
        sent = 0; got = 0; err = 0; cyc = 0;
        while (got < K && cyc < tmo) begin
            pix_in_TVALID   = (sent < nw);
            pix_in_TDATA    = (sent < nw) ? w[sent] : 16'd0;
            cent_out_TREADY = rnd(100) >= STALL_PCT;
            fi_fire = (cyc == inj_cycle); fi_id = target;
            #4;
            acc_in  = pix_in_TVALID & pix_in_TREADY;
            acc_out = cent_out_TVALID & cent_out_TREADY;
            ydat    = cent_out_TDATA;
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
        outcome = (got < K) ? 2 : (err > 0) ? 1 : 0;
    end
    endtask

    initial begin
        f = $fopen("stream.txt", "r"); for (k = 0; k < MAXW; k = k + 1) r = $fscanf(f, "%d", w[k]); $fclose(f);
        f = $fopen("golden.txt", "r"); for (k = 0; k < K; k = k + 1) r = $fscanf(f, "%d", gold[k]); $fclose(f);
        f = $fopen("nff.txt", "r"); r = $fscanf(f, "%d", nff); $fclose(f);
        nw = 0;                                    // words belonging to the first K clusters
        for (c = 0; c < K; c = c + 1) nw = nw + 3 + (w[nw] & 7) * (w[nw] & 7);
        tmo = 4 * (nw + 12 * K) + 200;             // well above the slowest fault-free run
        seed = SEED; cnt[0] = 0; cnt[1] = 0; cnt[2] = 0;
        #200;

        run_one(-1, -1);
        if (outcome != 0) begin
            $display("ABORT: fault-free run failed (outcome %0d, %0d errors, %0d outputs)", outcome, err, got);
            $finish;
        end
        $display("Fault-free run OK in %0d cycles. %0d flip-flops, %0d experiments.", cyc, nff, N_EXP);

        fo = $fopen("results.csv", "w");
        $fdisplay(fo, "exp,ff_id,cycle,outcome,errors");
        for (e = 0; e < N_EXP; e = e + 1) begin
            tgt = rnd(nff); icyc = 1 + rnd(nw);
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
