// Shared functional testbench: runs hdl/cg.v or the RTL exported by Vitis HLS
// (top module "cg", same ports). Random gaps on the input and back-pressure on the output.
`timescale 1ns/1ps
module tb_cg;
    parameter NW = 39616;         // words in stream.txt
    parameter NC = 2004;          // clusters in golden.txt
    parameter GAP_PCT = 10;       // % of cycles the source holds TVALID low
    parameter STALL_PCT = 20;     // % of cycles the sink is not ready
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [15:0] pix_in_TDATA = 0; reg pix_in_TVALID = 0; wire pix_in_TREADY;
    wire [31:0] cent_out_TDATA;   wire cent_out_TVALID;  reg cent_out_TREADY = 0;

    cg dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
            .pix_in_TDATA(pix_in_TDATA), .pix_in_TVALID(pix_in_TVALID), .pix_in_TREADY(pix_in_TREADY),
            .cent_out_TDATA(cent_out_TDATA), .cent_out_TVALID(cent_out_TVALID), .cent_out_TREADY(cent_out_TREADY));

    always #5 ap_clk = ~ap_clk;

    integer w [0:NW-1]; integer g [0:NC-1];
    integer f, r, k, sent = 0, got = 0, err = 0, cyc = 0;

    initial begin
        f = $fopen("stream.txt", "r"); for (k = 0; k < NW; k = k + 1) r = $fscanf(f, "%d", w[k]); $fclose(f);
        f = $fopen("golden.txt", "r"); for (k = 0; k < NC; k = k + 1) r = $fscanf(f, "%d", g[k]); $fclose(f);
        $dumpfile("tb_cg.vcd"); $dumpvars(0, tb_cg);
        repeat (5) @(posedge ap_clk);
        ap_rst_n <= 1;
    end

    always @(posedge ap_clk) if (ap_rst_n) begin
        cyc <= cyc + 1;
        if (pix_in_TVALID && pix_in_TREADY) sent = sent + 1;
        if (!pix_in_TVALID || pix_in_TREADY) begin        // hold data until accepted
            pix_in_TVALID <= (sent < NW) && (($urandom % 100) >= GAP_PCT);
            pix_in_TDATA  <= (sent < NW) ? w[sent] : 16'd0;
        end
        if (cent_out_TVALID && cent_out_TREADY) begin
            if (cent_out_TDATA !== g[got]) begin
                if (err < 10) $display("cluster %0d: got %h expected %h", got, cent_out_TDATA, g[got]);
                err = err + 1;
            end
            got = got + 1;
        end
        cent_out_TREADY <= ($urandom % 100) >= STALL_PCT;
        if (got == NC) begin
            $display("%s: %0d clusters, %0d errors, %0d cycles", err ? "FAIL" : "PASS", got, err, cyc);
            $finish;
        end
        if (cyc > 10 * NW) begin $display("TIMEOUT: %0d of %0d clusters", got, NC); $finish; end
    end
endmodule
