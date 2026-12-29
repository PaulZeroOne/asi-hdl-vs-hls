// Fault-injectable versions of the Xilinx flip-flops and LUTs. prepare.py swaps them into the
// netlist and gives every cell a unique FI_ID.
//   flip-flop: the stored value is inverted at one clock edge (a particle hits the register).
//   LUT      : one bit of the truth table is inverted and STAYS inverted while tb_fi.cfg_on is high
//              (a particle hits the configuration memory; only scrubbing repairs it).
// LUTs are written as multiplexer trees so that an unknown input only gives an unknown output
// when the result really depends on it, as in AMD's own models.
`timescale 1ps/1ps
module FI_FDRE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b0,
    parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_R_INVERTED = 1'b0)
    (output Q, input C, input CE, input D, input R);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.ff_on && (tb_fi.fi_id == FI_ID);
    always @(posedge C) q <= R ? 1'b0 : ((CE ? D : q) ^ hit);
endmodule
module FI_FDSE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b1,
    parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_S_INVERTED = 1'b0)
    (output Q, input C, input CE, input D, input S);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.ff_on && (tb_fi.fi_id == FI_ID);
    always @(posedge C) q <= S ? 1'b1 : ((CE ? D : q) ^ hit);
endmodule
module FI_FDCE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b0,
    parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_CLR_INVERTED = 1'b0)
    (output Q, input C, input CE, input D, input CLR);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.ff_on && (tb_fi.fi_id == FI_ID);
    always @(posedge C or posedge CLR) q <= CLR ? 1'b0 : ((CE ? D : q) ^ hit);
endmodule
module FI_FDPE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b1,
    parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_PRE_INVERTED = 1'b0)
    (output Q, input C, input CE, input D, input PRE);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.ff_on && (tb_fi.fi_id == FI_ID);
    always @(posedge C or posedge PRE) q <= PRE ? 1'b1 : ((CE ? D : q) ^ hit);
endmodule
module FI_LUT1 #(parameter integer FI_ID = 0, parameter [1:0] INIT = 2'd0)
    (output O, input I0);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [1:0] tt = INIT ^ (hit ? (2'd1 << tb_fi.fi_bit) : 2'd0);
    assign O = I0 ? tt[1] : tt[0];
endmodule
module FI_LUT2 #(parameter integer FI_ID = 0, parameter [3:0] INIT = 4'd0)
    (output O, input I0, input I1);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [3:0] tt = INIT ^ (hit ? (4'd1 << tb_fi.fi_bit) : 4'd0);
    wire [1:0] m1 = I1 ? tt[3:2] : tt[1:0];
    assign O = I0 ? m1[1] : m1[0];
endmodule
module FI_LUT3 #(parameter integer FI_ID = 0, parameter [7:0] INIT = 8'd0)
    (output O, input I0, input I1, input I2);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [7:0] tt = INIT ^ (hit ? (8'd1 << tb_fi.fi_bit) : 8'd0);
    wire [3:0] m2 = I2 ? tt[7:4] : tt[3:0];
    wire [1:0] m1 = I1 ? m2[3:2] : m2[1:0];
    assign O = I0 ? m1[1] : m1[0];
endmodule
module FI_LUT4 #(parameter integer FI_ID = 0, parameter [15:0] INIT = 16'd0)
    (output O, input I0, input I1, input I2, input I3);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [15:0] tt = INIT ^ (hit ? (16'd1 << tb_fi.fi_bit) : 16'd0);
    wire [7:0] m3 = I3 ? tt[15:8] : tt[7:0];
    wire [3:0] m2 = I2 ? m3[7:4] : m3[3:0];
    wire [1:0] m1 = I1 ? m2[3:2] : m2[1:0];
    assign O = I0 ? m1[1] : m1[0];
endmodule
module FI_LUT5 #(parameter integer FI_ID = 0, parameter [31:0] INIT = 32'd0)
    (output O, input I0, input I1, input I2, input I3, input I4);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [31:0] tt = INIT ^ (hit ? (32'd1 << tb_fi.fi_bit) : 32'd0);
    wire [15:0] m4 = I4 ? tt[31:16] : tt[15:0];
    wire [7:0] m3 = I3 ? m4[15:8] : m4[7:0];
    wire [3:0] m2 = I2 ? m3[7:4] : m3[3:0];
    wire [1:0] m1 = I1 ? m2[3:2] : m2[1:0];
    assign O = I0 ? m1[1] : m1[0];
endmodule
module FI_LUT6 #(parameter integer FI_ID = 0, parameter [63:0] INIT = 64'd0)
    (output O, input I0, input I1, input I2, input I3, input I4, input I5);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [63:0] tt = INIT ^ (hit ? (64'd1 << tb_fi.fi_bit) : 64'd0);
    wire [31:0] m5 = I5 ? tt[63:32] : tt[31:0];
    wire [15:0] m4 = I4 ? m5[31:16] : m5[15:0];
    wire [7:0] m3 = I3 ? m4[15:8] : m4[7:0];
    wire [3:0] m2 = I2 ? m3[7:4] : m3[3:0];
    wire [1:0] m1 = I1 ? m2[3:2] : m2[1:0];
    assign O = I0 ? m1[1] : m1[0];
endmodule
module FI_LUT6_2 #(parameter integer FI_ID = 0, parameter [63:0] INIT = 64'd0)
    (output O6, output O5, input I0, input I1, input I2, input I3, input I4, input I5);
    wire hit = tb_fi.cfg_on && (tb_fi.fi_id == FI_ID);
    wire [63:0] tt = INIT ^ (hit ? (64'd1 << tb_fi.fi_bit) : 64'd0);
    wire [31:0] tl = tt[31:0];
    wire [31:0] m5 = I5 ? tt[63:32] : tt[31:0];
    wire [15:0] m4 = I4 ? m5[31:16] : m5[15:0];
    wire [7:0] m3 = I3 ? m4[15:8] : m4[7:0];
    wire [3:0] m2 = I2 ? m3[7:4] : m3[3:0];
    wire [1:0] m1 = I1 ? m2[3:2] : m2[1:0];
    wire [15:0] n4 = I4 ? tl[31:16] : tl[15:0];
    wire [7:0] n3 = I3 ? n4[15:8] : n4[7:0];
    wire [3:0] n2 = I2 ? n3[7:4] : n3[3:0];
    wire [1:0] n1 = I1 ? n2[3:2] : n2[1:0];
    assign O6 = I0 ? m1[1] : m1[0];
    assign O5 = I0 ? n1[1] : n1[0];
endmodule
