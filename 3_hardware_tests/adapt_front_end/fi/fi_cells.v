// Fault-injectable replacements for the Xilinx flip-flop primitives.
// prepare.py swaps every FDRE/FDSE/FDCE/FDPE in the netlist for these and
// gives each one a unique FI_ID. When tb_fi.fi_fire is high at a clock edge and
// tb_fi.fi_id matches, the value stored at that edge is inverted (one SEU).
`timescale 1ps/1ps
module FI_FDRE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b0,
                 parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_R_INVERTED = 1'b0)
                (output Q, input C, input CE, input D, input R);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.fi_fire && (tb_fi.fi_id == FI_ID);
    always @(posedge C) q <= R ? 1'b0 : ((CE ? D : q) ^ hit);
endmodule

module FI_FDSE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b1,
                 parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_S_INVERTED = 1'b0)
                (output Q, input C, input CE, input D, input S);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.fi_fire && (tb_fi.fi_id == FI_ID);
    always @(posedge C) q <= S ? 1'b1 : ((CE ? D : q) ^ hit);
endmodule

module FI_FDCE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b0,
                 parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_CLR_INVERTED = 1'b0)
                (output Q, input C, input CE, input D, input CLR);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.fi_fire && (tb_fi.fi_id == FI_ID);
    always @(posedge C or posedge CLR) q <= CLR ? 1'b0 : ((CE ? D : q) ^ hit);
endmodule

module FI_FDPE #(parameter integer FI_ID = 0, parameter [0:0] INIT = 1'b1,
                 parameter [0:0] IS_C_INVERTED = 1'b0, IS_D_INVERTED = 1'b0, IS_PRE_INVERTED = 1'b0)
                (output Q, input C, input CE, input D, input PRE);
    reg q = INIT; assign Q = q;
    wire hit = tb_fi.fi_fire && (tb_fi.fi_id == FI_ID);
    always @(posedge C or posedge PRE) q <= PRE ? 1'b1 : ((CE ? D : q) ^ hit);
endmodule
