// Shared functional testbench: hdl/cloudtail.v or the RTL exported by Vitis HLS (top "cloudtail").
`timescale 1ns/1ps
module tb_cloudtail;
    parameter NT = 64, GAP_PCT = 10, STALL_PCT = 20;
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [23:0] feat_in_TDATA = 0; reg feat_in_TVALID = 0; wire feat_in_TREADY;
    wire [63:0] dec_out_TDATA; wire dec_out_TVALID; reg dec_out_TREADY = 0;
    cloudtail dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
                   .feat_in_TDATA(feat_in_TDATA), .feat_in_TVALID(feat_in_TVALID), .feat_in_TREADY(feat_in_TREADY),
                   .dec_out_TDATA(dec_out_TDATA), .dec_out_TVALID(dec_out_TVALID), .dec_out_TREADY(dec_out_TREADY));
    always #5 ap_clk = ~ap_clk;
    reg [23:0] ft [0:64*NT-1]; reg [63:0] gold [0:NT-1];
    integer sent = 0, got = 0, err = 0, cyc = 0;
    wire cloudy = $signed(dec_out_TDATA[63:32]) > $signed(dec_out_TDATA[31:0]);
    initial begin
        $readmemh("features.txt", ft); $readmemh("golden.txt", gold);
        $dumpfile("tb_cloudtail.vcd"); $dumpvars(1, tb_cloudtail);
        repeat (5) @(posedge ap_clk); ap_rst_n <= 1;
    end
    always @(posedge ap_clk) if (ap_rst_n) begin
        cyc <= cyc + 1;
        if (feat_in_TVALID && feat_in_TREADY) sent = sent + 1;
        if (!feat_in_TVALID || feat_in_TREADY) begin
            feat_in_TVALID <= (sent < 64*NT) && (($urandom % 100) >= GAP_PCT);
            feat_in_TDATA  <= (sent < 64*NT) ? ft[sent] : 24'd0;
        end
        if (dec_out_TVALID && dec_out_TREADY) begin
            if (dec_out_TDATA !== gold[got]) begin
                if (err < 10) $display("tile %0d: got %h expected %h", got, dec_out_TDATA, gold[got]);
                err = err + 1;
            end
            got = got + 1;
        end
        dec_out_TREADY <= ($urandom % 100) >= STALL_PCT;
        if (got == NT) begin
            $display("%s: %0d tiles, %0d errors, %0d cycles per tile", err ? "FAIL" : "PASS", got, err, cyc / NT);
            $finish;
        end
        if (cyc > 100000 * NT) begin $display("TIMEOUT: %0d of %0d", got, NT); $finish; end
    end
endmodule
