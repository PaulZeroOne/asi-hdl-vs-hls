// One ADAPT ALPHA front end in hand-written RTL: pedestal subtraction, four windowed integrals and
// zero suppression for 16 channels x 256 samples. Same ports and same results as the published HLS code.
// Instead of storing all samples and 257 prefix sums, each window has a running sum per channel, and a
// sample is added when it lies inside the window. No block RAM and no DSP.
//   start (4 clocks): read the window limits, clear the sums
//   P1 sample register (the pedestal arrives in the same clock)   P2 difference + "inside window" flags
//   P3 running sums        then 4 output words
// Signals to probe: state, scnt, v1, v2, oidx, ap_start, ap_ready, packet_samples_read, zeroed_integrals_write
`timescale 1ns/1ps
module afe (
    input  wire         ap_clk,
    input  wire         ap_rst,
    input  wire         ap_start,
    output wire         ap_done,
    output wire         ap_idle,
    output wire         ap_ready,
    input  wire [255:0] packet_samples_dout,
    input  wire         packet_samples_empty_n,
    output wire         packet_samples_read,
    input  wire [7:0]   bank,
    input  wire [7:0]   starting_sample_number,
    input  wire [15:0]  base_addr,
    output wire [8:0]   peds_address0,
    output wire         peds_ce0,
    input  wire [255:0] peds_q0,
    output wire [2:0]   bounds_address0,
    output wire         bounds_ce0,
    input  wire [15:0]  bounds_q0,
    output wire [2:0]   bounds_address1,
    output wire         bounds_ce1,
    input  wire [15:0]  bounds_q1,
    output wire [1:0]   zero_thresholds_address0,
    output wire         zero_thresholds_ce0,
    input  wire [31:0]  zero_thresholds_q0,
    output wire [511:0] zeroed_integrals_din,
    input  wire         zeroed_integrals_full_n,
    output wire         zeroed_integrals_write
);
    localparam IDLE = 2'd0, SAMPLE = 2'd1, DRAIN = 2'd2, OUT = 2'd3;
    reg  [1:0] state;
    reg  [2:0] k;                          // window limits read so far
    reg  [7:0] scnt;                       // samples taken
    reg  [1:0] oidx;                       // integral being written
    reg        v1, v2;
    wire       load  = (state == IDLE) & ap_start & (k < 3'd4);
    wire       take  = packet_samples_read;
    wire       write = zeroed_integrals_write;

    // ---- window limits: (limit + base) modulo 256 is the wrapped position
    reg  [7:0] wstart [0:3], wend [0:3];
    assign bounds_address0 = {k[1:0], 1'b0};
    assign bounds_address1 = {k[1:0], 1'b1};
    assign bounds_ce0 = load;
    assign bounds_ce1 = load;
    wire [1:0] kd = k[1:0] - 2'd1;         // the memory answers one clock later

    // ---- samples
    assign packet_samples_read = (state == SAMPLE) & packet_samples_empty_n;
    assign peds_address0 = {bank[0], starting_sample_number + scnt};
    assign peds_ce0      = take;
    (* shreg_extract = "no" *) reg [7:0] s1;
    reg [255:0] x1;
    reg [3:0]   in2;
    reg signed [16:0] d2 [0:15];
    reg signed [24:0] acc [0:63];          // 256 x 17-bit differences always fit in 25 bits

    integer i, c;
    always @(posedge ap_clk) begin
        if ((state == IDLE) & (k != 3'd0)) begin
            wstart[kd] <= bounds_q0[7:0] + base_addr[7:0];
            wend[kd]   <= bounds_q1[7:0] + base_addr[7:0];
        end
        if (take) begin x1 <= packet_samples_dout; s1 <= scnt; end
        for (c = 0; c < 16; c = c + 1)
            d2[c] <= {1'b0, x1[16*c +: 16]} - {1'b0, peds_q0[16*c +: 16]};
        for (i = 0; i < 4; i = i + 1)
            in2[i] <= (wend[i] < wstart[i]) ? (s1 >= wstart[i]) | (s1 <= wend[i])
                                            : (s1 >= wstart[i]) & (s1 <= wend[i]);
        for (i = 0; i < 4; i = i + 1) for (c = 0; c < 16; c = c + 1)
            if (state == IDLE) acc[16*i + c] <= 25'sd0;
            else if (v2 & in2[i]) acc[16*i + c] <= acc[16*i + c] + d2[c];
    end

    // ---- output: threshold of the next integral is read one clock ahead
    assign zero_thresholds_address0 = oidx + {1'b0, write};
    assign zero_thresholds_ce0      = (state == DRAIN) | (state == OUT);
    assign zeroed_integrals_write   = (state == OUT) & zeroed_integrals_full_n;
    genvar g;
    generate for (g = 0; g < 16; g = g + 1) begin : o
        wire signed [24:0] a = acc[{oidx, 4'd0} + g];
        wire signed [31:0] w = {{7{a[24]}}, a};
        assign zeroed_integrals_din[32*g +: 32] = (w < $signed(zero_thresholds_q0)) ? 32'd0 : w;
    end endgenerate

    // ---- control
    assign ap_done  = write & (oidx == 2'd3);
    assign ap_ready = ap_done;
    assign ap_idle  = (state == IDLE) & ~ap_start;
    always @(posedge ap_clk) begin
        if (ap_rst) begin
            state <= IDLE; k <= 3'd0; scnt <= 8'd0; oidx <= 2'd0; v1 <= 1'b0; v2 <= 1'b0;
        end else begin
            v1 <= take; v2 <= v1;
            case (state)
                IDLE:   if (k == 3'd4) begin k <= 3'd0; state <= SAMPLE; end
                        else if (ap_start) k <= k + 3'd1;
                SAMPLE: if (take) begin scnt <= scnt + 8'd1; if (scnt == 8'd255) state <= DRAIN; end
                DRAIN:  if (~v1 & ~v2) state <= OUT;
                OUT:    if (write) begin oidx <= oidx + 2'd1; if (oidx == 2'd3) state <= IDLE; end
            endcase
        end
    end
endmodule
