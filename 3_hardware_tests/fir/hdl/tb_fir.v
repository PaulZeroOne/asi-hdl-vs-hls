// Shared testbench: works for hdl/fir.v and for the RTL exported by Vitis HLS
// (top module "fir", same ports). Random back-pressure on the output.
`timescale 1ns/1ps
module tb_fir;
    parameter NS = 2125;          // number of samples in input.txt
    parameter STALL_PCT = 20;     // % of cycles the sink is not ready
    reg ap_clk = 0, ap_rst_n = 0;
    reg  [15:0] x_in_TDATA = 0; reg x_in_TVALID = 0; wire x_in_TREADY;
    wire [31:0] y_out_TDATA;    wire y_out_TVALID;   reg y_out_TREADY = 0;

    fir dut (.ap_clk(ap_clk), .ap_rst_n(ap_rst_n),
             .x_in_TDATA(x_in_TDATA), .x_in_TVALID(x_in_TVALID), .x_in_TREADY(x_in_TREADY),
             .y_out_TDATA(y_out_TDATA), .y_out_TVALID(y_out_TVALID), .y_out_TREADY(y_out_TREADY));

    always #5 ap_clk = ~ap_clk;   // 100 MHz

    integer xin [0:NS-1]; integer gold [0:NS-1];
    integer fi, fg, k, r, sent = 0, got = 0, err = 0, cyc = 0, first_out = -1;

    initial begin
        fi = $fopen("input.txt", "r"); fg = $fopen("golden.txt", "r");
        if (fi == 0 || fg == 0) begin $display("missing vector files"); $finish; end
        for (k = 0; k < NS; k = k + 1) begin r = $fscanf(fi, "%d", xin[k]); r = $fscanf(fg, "%d", gold[k]); end
        $dumpfile("tb_fir.vcd"); $dumpvars(0, tb_fir);
        repeat (5) @(posedge ap_clk);
        ap_rst_n <= 1;
    end

    always @(posedge ap_clk) if (ap_rst_n) begin
        cyc <= cyc + 1;
        // source: present the next sample until it is accepted
        if (x_in_TVALID && x_in_TREADY) sent = sent + 1;
        x_in_TVALID <= (sent < NS);
        x_in_TDATA  <= (sent < NS) ? xin[sent] : 16'd0;
        // sink: check every accepted output word
        if (y_out_TVALID && y_out_TREADY) begin
            if (first_out < 0) first_out = cyc;
            if ($signed(y_out_TDATA) !== gold[got]) begin
                if (err < 10) $display("sample %0d: got %0d expected %0d", got, $signed(y_out_TDATA), gold[got]);
                err = err + 1;
            end
            got = got + 1;
        end
        y_out_TREADY <= ($urandom % 100) >= STALL_PCT;
        if (got == NS) begin
            $display("%s: %0d samples, %0d errors, %0d cycles, first output at cycle %0d",
                     err ? "FAIL" : "PASS", got, err, cyc, first_out);
            $finish;
        end
        if (cyc > 20*NS) begin $display("TIMEOUT: %0d of %0d outputs", got, NS); $finish; end
    end
endmodule
