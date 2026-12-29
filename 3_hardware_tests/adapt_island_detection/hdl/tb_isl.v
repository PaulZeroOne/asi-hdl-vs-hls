// Functional test, for the HDL version or for the Verilog that Vitis generates (same ports).
// Checks every beat and every centroid of 400 events, first at full speed, then with random
// input gaps and output stalls. Prints the latency and the shortest event interval.
// Signals to probe: merged_integrals_TVALID/TREADY, integ_out_TVALID/TREADY,
//                   cent_out_TVALID/TREADY/TDATA, ei, ec, err
`timescale 1ns/1ps
module tb_isl;
    localparam E = 400, NB = E * 20;
    reg ap_clk = 0, ap_rst_n = 1;   // starts high: the Vitis RTL needs to see reset fall
    reg [511:0] din = 0; reg vin = 0; wire rin;
    wire [511:0] yi; wire vi; reg ri = 0;
    wire [47:0] yc; wire vc; reg rc = 0;
    isl dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
             .merged_integrals_TDATA(din), .merged_integrals_TVALID(vin), .merged_integrals_TREADY(rin),
             .integ_out_TDATA(yi), .integ_out_TVALID(vi), .integ_out_TREADY(ri),
             .cent_out_TDATA(yc), .cent_out_TVALID(vc), .cent_out_TREADY(rc));
    always #5 ap_clk = ~ap_clk;
    reg [511:0] b [0:NB-1]; reg [47:0] c [0:E-1];
    integer t0 [0:E-1];
    integer s, ei, ec, err, cyc, pct, lat, latmax, ph, tl, iv, ivmax;
    integer total = 0;
    reg ai, ao, ac; reg [511:0] yi1; reg [47:0] yc1;
    initial begin
        $readmemh("beats.txt", b); $readmemh("centroids.txt", c);
        for (ph = 0; ph < 2; ph = ph + 1) begin
            pct = ph * 30; #1 ap_rst_n = 0; vin = 0; ri = 0; rc = 0;
            s = 0; ei = 0; ec = 0; err = 0; cyc = 0; latmax = 0; ivmax = 0; tl = 0;
            repeat (20) @(negedge ap_clk);
            ap_rst_n = 1;
            while ((ei < NB || ec < E) && cyc < 2000000) begin
                if (!vin || ai) vin = (s < NB) && ($urandom % 100 >= pct);   // keep TVALID until accepted
                din = vin ? b[s] : 512'bx;
                ri = $urandom % 100 >= pct; rc = $urandom % 100 >= pct;
                #4 ai = vin & rin; ao = vi & ri; ac = vc & rc; yi1 = yi; yc1 = yc;
                if (ai && s % 20 == 0) t0[s / 20] = cyc;
                if (ai) s = s + 1;
                if (ao) begin if (yi1 !== b[ei]) err = err + 1; ei = ei + 1; end
                if (ac) begin
                    if (yc1 !== c[ec]) err = err + 1;
                    lat = cyc - t0[ec]; if (lat > latmax) latmax = lat;
                    iv = cyc - tl; tl = cyc; if (ec > 0 && iv > ivmax) ivmax = iv;
                    ec = ec + 1;
                end
                cyc = cyc + 1; @(negedge ap_clk);
            end
            $display("%0s: %0s  %0d beats, %0d centroids, %0d errors, %0d cycles/event, longest latency %0d, longest interval %0d",
                     ph ? "random gaps and stalls" : "full speed", (err == 0 && ei == NB && ec == E) ? "PASS" : "FAIL",
                     ei, ec, err, cyc / E, latmax, ivmax);
            if (err != 0 || ei != NB || ec != E) total = total + 1;
        end
        $display(total == 0 ? "ALL PASS" : "FAILED");
        $finish;
    end
endmodule
