// Fault-injection campaign on a post-synthesis netlist of module "fir".
// Each experiment: reset, stream the first K samples with random back-pressure,
// flip one random flip-flop at one random cycle, compare every output with golden.
// Outcome: 0 masked, 1 SDC (wrong output), 2 hang (outputs stop).
`timescale 1ns/1ps
module tb_fi;
    parameter integer N_EXP = 2000;
    parameter integer K = 256;          // samples per experiment
    parameter integer STALL_PCT = 20;   // % of cycles the sink is not ready
    parameter integer SEED = 1;

    reg ap_clk = 0, ap_rst_n = 0;
    reg [15:0] x_in_TDATA = 0; reg x_in_TVALID = 0; wire x_in_TREADY;
    wire [31:0] y_out_TDATA;   wire y_out_TVALID;   reg y_out_TREADY = 0;
    reg fi_fire = 0; integer fi_id = -1;   // read by the FI_* cells

    fir dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
             .x_in_TDATA(x_in_TDATA), .x_in_TVALID(x_in_TVALID), .x_in_TREADY(x_in_TREADY),
             .y_out_TDATA(y_out_TDATA), .y_out_TVALID(y_out_TVALID), .y_out_TREADY(y_out_TREADY));

    always #5 ap_clk = ~ap_clk;

    integer xin [0:K-1]; integer gold [0:K-1];
    integer f, r, k, e, nff, seed, sent, got, err, cyc, tgt, icyc, outcome, fo;
    integer cnt [0:2];
    reg acc_in, acc_out; reg [31:0] ydat;

    function integer rnd(input integer n); begin rnd = ($random(seed) & 32'h7fffffff) % n; end endfunction

    task run_one(input integer target, input integer inj_cycle);
    begin
        @(negedge ap_clk); ap_rst_n = 0; x_in_TVALID = 0; y_out_TREADY = 0; fi_fire = 0;
        repeat (4) @(negedge ap_clk);
        ap_rst_n = 1;
        sent = 0; got = 0; err = 0; cyc = 0;
        while (got < K && cyc < 8 * K + 100) begin
            // keep the stream running with zeros after the K test samples, so a
            // stall-type pipeline (the HLS default) pushes its last results out
            x_in_TVALID  = 1'b1;
            x_in_TDATA   = (sent < K) ? xin[sent] : 16'd0;
            y_out_TREADY = rnd(100) >= STALL_PCT;
            fi_fire = (cyc == inj_cycle); fi_id = target;
            #4;   // sample handshakes just before the rising edge
            acc_in  = x_in_TVALID & x_in_TREADY;
            acc_out = y_out_TVALID & y_out_TREADY;
            ydat    = y_out_TDATA;
            @(posedge ap_clk);
            if (acc_in) sent = sent + 1;
            if (acc_out) begin
                if ($signed(ydat) !== gold[got]) err = err + 1;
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
        f = $fopen("input.txt", "r");  for (k = 0; k < K; k = k + 1) r = $fscanf(f, "%d", xin[k]);  $fclose(f);
        f = $fopen("golden.txt", "r"); for (k = 0; k < K; k = k + 1) r = $fscanf(f, "%d", gold[k]); $fclose(f);
        f = $fopen("nff.txt", "r"); r = $fscanf(f, "%d", nff); $fclose(f);
        seed = SEED; cnt[0] = 0; cnt[1] = 0; cnt[2] = 0;
        #200;   // let the global set/reset pulse of the Xilinx models finish

        run_one(-1, -1);   // fault-free reference run
        if (outcome != 0) begin
            $display("ABORT: fault-free run failed (outcome %0d, %0d errors, %0d outputs)", outcome, err, got);
            $finish;
        end
        $display("Fault-free run OK. %0d flip-flops, %0d experiments.", nff, N_EXP);

        fo = $fopen("results.csv", "w");
        $fdisplay(fo, "exp,ff_id,cycle,outcome,errors");
        for (e = 0; e < N_EXP; e = e + 1) begin
            tgt = rnd(nff); icyc = 1 + rnd(K);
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
