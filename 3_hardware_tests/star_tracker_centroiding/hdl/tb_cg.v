// Functional test, for the HDL version or for the Verilog that Vitis generates (same ports): 2000 stars at full
// speed, then with random input gaps and output stalls. Prints the average distance between stars.
// Signals to probe: pix_empty_n, pix_read, cent_full_n, cent_write, cent_din, i, no, err
`timescale 1ns/1ps
module tb_cg;
    localparam E = 2000;
    reg ap_clk = 0, ap_rst = 0, ap_start = 0, empty_n = 0, full_n = 0; reg [15:0] dout = 0;
    reg [15:0] w [0:39887], gold [0:2*E-1]; reg [31:0] sz [0:E-1];
    wire rd, wr, d, id, r; wire [13:0] y; reg [13:0] y1; reg a_rd, a_wr;
    cg dut (.ap_clk(ap_clk), .ap_rst(ap_rst), .ap_start(ap_start), .ap_done(d), .ap_idle(id), .ap_ready(r),
            .pix_dout(dout), .pix_empty_n(empty_n), .pix_read(rd), .cent_din(y), .cent_full_n(full_n), .cent_write(wr));
    always #5 ap_clk = ~ap_clk;
    integer i, no, err, cyc, words, ph, pct, total = 0;
    initial begin
        $readmemh("stream.txt", w); $readmemh("sizes.txt", sz); $readmemh("golden.txt", gold);
        words = sz[E-1][31:16] + sz[E-1][15:0];
        for (ph = 0; ph < 2; ph = ph + 1) begin
            pct = ph * 40; i = 0; no = 0; err = 0; cyc = 0; a_rd = 0;
            @(negedge ap_clk); ap_rst = 1; ap_start = 0; empty_n = 0; repeat (8) @(negedge ap_clk); ap_rst = 0; ap_start = 1;
            while (no < 2 * E && cyc < 400000) begin
                if (!empty_n || a_rd) empty_n = (i < words) && ($urandom % 100 >= pct);
                dout = empty_n ? w[i] : 16'hxxxx; full_n = $urandom % 100 >= pct;
                #4 a_rd = rd & empty_n; a_wr = wr & full_n; y1 = y;
                if (a_rd) i = i + 1;
                if (a_wr) begin if (y1 !== gold[no][13:0]) err = err + 1; no = no + 1; end
                cyc = cyc + 1; @(negedge ap_clk);
            end
            $display("%0s: %0d results, %0d errors, %0d clocks for %0d words", ph ? "gaps and stalls" : "full speed", no, err, cyc, words);
            if (err != 0 || no != 2 * E) total = total + 1;
        end
        if (total == 0) $display("PASS"); else $display("FAIL");
        $finish;
    end
endmodule
