// Functional test, for the HDL version or for the Verilog that Vitis generates (same ports): 3000 flares.
// Signals to probe: ap_start, ap_done, warn, warn_ap_vld, n, err
`timescale 1ns/1ps
module tb_esperta;
    localparam E = 3000;
    reg ap_clk = 0, ap_rst = 0, ap_start = 0; reg [95:0] fl [0:E-1]; reg [7:0] gold [0:E-1]; reg [95:0] in = 0;
    wire ap_done, ap_idle, ap_ready, vld; wire [5:0] warn;
    esperta dut (.ap_clk(ap_clk), .ap_rst(ap_rst), .ap_start(ap_start), .ap_done(ap_done), .ap_idle(ap_idle), .ap_ready(ap_ready),
                 .longitude(in[31:0]), .sxr(in[63:32]), .radio(in[95:64]), .warn(warn), .warn_ap_vld(vld));
    always #5 ap_clk = ~ap_clk;
    integer n, err = 0, cyc, lat = 0; reg got;
    initial begin
        $readmemh("flares.txt", fl); $readmemh("golden.txt", gold);
        @(negedge ap_clk); ap_rst = 1; repeat (8) @(negedge ap_clk); ap_rst = 0;
        for (n = 0; n < E; n = n + 1) begin
            in = fl[n]; ap_start = 1; got = 0; cyc = 0;
            while (!got && cyc < 2000) begin
                #4; if (vld) begin got = 1; if (warn !== gold[n][5:0]) err = err + 1; end
                cyc = cyc + 1; @(negedge ap_clk);
            end
            if (!got) err = err + 1;
            if (cyc > lat) lat = cyc;
            ap_start = 0; repeat ($urandom % 3) @(negedge ap_clk);
        end
        $display("%0s: %0d flares, %0d errors, %0d clocks per flare", err == 0 ? "PASS" : "FAIL", E, err, lat);
        $finish;
    end
endmodule
