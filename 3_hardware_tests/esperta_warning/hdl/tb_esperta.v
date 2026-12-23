// Shared functional testbench: hdl/esperta.v or the RTL exported by Vitis HLS (top "esperta").
`timescale 1ns/1ps
module tb_esperta;
    parameter NF = 3000, GAP_PCT = 10, STALL_PCT = 20;
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [127:0] flare_in_TDATA = 0; reg flare_in_TVALID = 0; wire flare_in_TREADY;
    wire [7:0] warn_out_TDATA; wire warn_out_TVALID; reg warn_out_TREADY = 0;
    esperta dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
                 .flare_in_TDATA(flare_in_TDATA), .flare_in_TVALID(flare_in_TVALID), .flare_in_TREADY(flare_in_TREADY),
                 .warn_out_TDATA(warn_out_TDATA), .warn_out_TVALID(warn_out_TVALID), .warn_out_TREADY(warn_out_TREADY));
    always #5 ap_clk = ~ap_clk;
    reg [127:0] fl [0:NF-1]; reg [7:0] gold [0:NF-1];
    integer sent = 0, got = 0, err = 0, cyc = 0;
    initial begin
        $readmemh("flares.txt", fl); $readmemh("golden.txt", gold);
        $dumpfile("tb_esperta.vcd"); $dumpvars(0, tb_esperta);
        repeat (5) @(posedge ap_clk); ap_rst_n <= 1;
    end
    always @(posedge ap_clk) if (ap_rst_n) begin
        cyc <= cyc + 1;
        if (flare_in_TVALID && flare_in_TREADY) sent = sent + 1;
        if (!flare_in_TVALID || flare_in_TREADY) begin
            flare_in_TVALID <= (($urandom % 100) >= GAP_PCT);   // zeros after the last flare, to drain HLS pipelines
            flare_in_TDATA  <= (sent < NF) ? fl[sent] : 128'd0;
        end
        if (warn_out_TVALID && warn_out_TREADY) begin
            if (warn_out_TDATA[5:0] !== gold[got][5:0]) begin
                if (err < 10) $display("flare %0d: got %h expected %h", got, warn_out_TDATA, gold[got]);
                err = err + 1;
            end
            got = got + 1;
        end
        warn_out_TREADY <= ($urandom % 100) >= STALL_PCT;
        if (got == NF) begin
            $display("%s: %0d flares, %0d errors, %0d cycles (%0d per flare)", err ? "FAIL" : "PASS", got, err, cyc, cyc / NF);
            $finish;
        end
        if (cyc > 100 * NF) begin $display("TIMEOUT: %0d of %0d", got, NF); $finish; end
    end
endmodule
