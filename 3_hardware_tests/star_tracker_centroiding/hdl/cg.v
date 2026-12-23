// Centre-of-gravity centroiding, hand-written RTL. Same ports, stream format and
// word lengths as the HLS version (S 17 bit, Sx/Sy 20 bit, 7-bit quotient with
// 4 fractional bits, 10.4 outputs). One cluster at a time:
//   header (3 words) -> N*N pixels (1 per clock) -> 1 setup cycle ->
//   7-cycle restoring division (x and y in parallel) -> output word.
`timescale 1ns/1ps
module cg (
    input  wire        ap_clk,
    input  wire        ap_rst_n,
    input  wire [15:0] pix_in_TDATA,
    input  wire        pix_in_TVALID,
    output wire        pix_in_TREADY,
    output wire [31:0] cent_out_TDATA,
    output wire        cent_out_TVALID,
    input  wire        cent_out_TREADY
);
    localparam S_N = 3'd0, S_X = 3'd1, S_Y = 3'd2, S_ACC = 3'd3, S_PREP = 3'd4, S_DIV = 3'd5, S_OUT = 3'd6;

    reg  [2:0]  state;
    reg  [2:0]  n, dx, dy;
    reg  [5:0]  total, cnt;
    reg  [9:0]  x, y;
    reg  [16:0] s;
    reg  [19:0] sx, sy;
    reg  [23:0] remx, remy;
    reg  [6:0]  qx, qy;
    reg  [2:0]  bit_i;

    wire take = pix_in_TVALID & pix_in_TREADY;
    wire [11:0] p = pix_in_TDATA[11:0];
    assign pix_in_TREADY   = ap_rst_n & (state <= S_ACC);
    assign cent_out_TVALID = (state == S_OUT);
    wire [13:0] xc = {x, 4'b0} + qx;
    wire [13:0] yc = {y, 4'b0} + qy;
    assign cent_out_TDATA  = {2'b0, yc, 2'b0, xc};

    wire [23:0] d_sh = {7'b0, s} << bit_i;     // divisor aligned to the current quotient bit

    always @(posedge ap_clk) begin
        if (!ap_rst_n) begin
            state <= S_N;
            n <= 0; dx <= 0; dy <= 0; total <= 0; cnt <= 0; x <= 0; y <= 0;
            s <= 0; sx <= 0; sy <= 0; remx <= 0; remy <= 0; qx <= 0; qy <= 0; bit_i <= 0;
        end else case (state)
            S_N:   if (take) begin n <= pix_in_TDATA[2:0]; total <= pix_in_TDATA[2:0] * pix_in_TDATA[2:0]; state <= S_X; end
            S_X:   if (take) begin x <= pix_in_TDATA[9:0]; state <= S_Y; end
            S_Y:   if (take) begin
                       y <= pix_in_TDATA[9:0];
                       s <= 0; sx <= 0; sy <= 0; dx <= 0; dy <= 0; cnt <= 0;
                       state <= (total == 0) ? S_PREP : S_ACC;
                   end
            S_ACC: if (take) begin
                       s  <= s  + p;
                       sx <= sx + p * dx;
                       sy <= sy + p * dy;
                       if (dx == n - 1) begin dx <= 0; dy <= dy + 1; end else dx <= dx + 1;
                       cnt <= cnt + 1;
                       if (cnt == total - 1) state <= S_PREP;
                   end
            S_PREP: begin
                       remx <= {sx, 4'b0}; remy <= {sy, 4'b0};
                       qx <= 0; qy <= 0; bit_i <= 3'd6;
                       state <= (s == 0) ? S_OUT : S_DIV;
                   end
            S_DIV: begin
                       if (remx >= d_sh) begin remx <= remx - d_sh; qx[bit_i] <= 1'b1; end
                       if (remy >= d_sh) begin remy <= remy - d_sh; qy[bit_i] <= 1'b1; end
                       if (bit_i == 0) state <= S_OUT; else bit_i <= bit_i - 1;
                   end
            S_OUT: if (cent_out_TREADY) state <= S_N;
            default: state <= S_N;
        endcase
    end
endmodule
