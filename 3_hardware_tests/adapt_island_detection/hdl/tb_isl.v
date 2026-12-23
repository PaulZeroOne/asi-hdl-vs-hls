// Shared functional testbench: hdl/isl.v or the RTL exported by Vitis HLS (top "isl").
`timescale 1ns/1ps
module tb_isl;
    parameter NE = 400, GAP_PCT = 10, STALL_PCT = 20;
    localparam NB = NE * 20;
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [511:0] merged_integrals_TDATA = 0; reg merged_integrals_TVALID = 0; wire merged_integrals_TREADY;
    wire [511:0] integ_out_TDATA; wire integ_out_TVALID; reg integ_out_TREADY = 0;
    wire [47:0] cent_out_TDATA; wire cent_out_TVALID; reg cent_out_TREADY = 0;
    isl dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
             .merged_integrals_TDATA(merged_integrals_TDATA), .merged_integrals_TVALID(merged_integrals_TVALID),
             .merged_integrals_TREADY(merged_integrals_TREADY),
             .integ_out_TDATA(integ_out_TDATA), .integ_out_TVALID(integ_out_TVALID), .integ_out_TREADY(integ_out_TREADY),
             .cent_out_TDATA(cent_out_TDATA), .cent_out_TVALID(cent_out_TVALID), .cent_out_TREADY(cent_out_TREADY));
    always #5 ap_clk = ~ap_clk;
    reg [511:0] din [0:NB-1]; reg [511:0] gi [0:NB-1]; reg [47:0] gc [0:NE-1];
    integer sent = 0, goti = 0, gotc = 0, err = 0, cyc = 0;
    initial begin
        $readmemh("integrals.txt", din); $readmemh("golden_integrals.txt", gi); $readmemh("golden_centroid.txt", gc);
        $dumpfile("tb_isl.vcd"); $dumpvars(1, tb_isl);
        repeat (5) @(posedge ap_clk); ap_rst_n <= 1;
    end
    always @(posedge ap_clk) if (ap_rst_n) begin
        cyc <= cyc + 1;
        if (merged_integrals_TVALID && merged_integrals_TREADY) sent = sent + 1;
        if (!merged_integrals_TVALID || merged_integrals_TREADY) begin
            merged_integrals_TVALID <= (sent < NB) && (($urandom % 100) >= GAP_PCT);
            merged_integrals_TDATA  <= (sent < NB) ? din[sent] : 512'd0;
        end
        if (integ_out_TVALID && integ_out_TREADY) begin
            if (integ_out_TDATA !== gi[goti]) begin if (err < 5) $display("integral beat %0d mismatch", goti); err = err + 1; end
            goti = goti + 1;
        end
        if (cent_out_TVALID && cent_out_TREADY) begin
            if (cent_out_TDATA !== gc[gotc]) begin
                if (err < 5) $display("centroid %0d: got %h expected %h", gotc, cent_out_TDATA, gc[gotc]);
                err = err + 1;
            end
            gotc = gotc + 1;
        end
        integ_out_TREADY <= ($urandom % 100) >= STALL_PCT;
        cent_out_TREADY  <= ($urandom % 100) >= STALL_PCT;
        if (goti == NB && gotc == NE) begin
            $display("%s: %0d events, %0d errors, %0d cycles (%0d per event)", err ? "FAIL" : "PASS", NE, err, cyc, cyc / NE);
            $finish;
        end
        if (cyc > 50 * NB) begin $display("TIMEOUT: %0d beats, %0d centroids", goti, gotc); $finish; end
    end
endmodule
