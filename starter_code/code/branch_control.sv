/*
 * Module: branch_control
 *
 * Description: Branch control logic. Only sets the branch control bits based on the
 * branch instruction
 *
 * Inputs:
 * 1) 7-bit instruction opcode opcode_i
 * 2) 3-bit funct3 funct3_i
 * 3) 32-bit rs1 data rs1_i
 * 4) 32-bit rs2 data rs2_i
 *
 * Outputs:
 * 1) 1-bit operands are equal signal breq_o
 * 2) 1-bit rs1 < rs2 signal brlt_o
 */
`include "constants.svh"

 module branch_control #(
    parameter int DWIDTH=32
)(
    // inputs
    input logic [6:0] opcode_i,
    input logic [2:0] funct3_i,
    input logic [DWIDTH-1:0] rs1_i,
    input logic [DWIDTH-1:0] rs2_i,
    // outputs
    output logic breq_o,
    output logic brlt_o
);

    // Signed or unsigned rs1 < rs2 comparison, selected by funct3.
    function automatic logic branch_less(input logic [DWIDTH-1:0] a,
                                         input logic [DWIDTH-1:0] b,
                                         input logic unsigned_cmp);
        branch_less = unsigned_cmp ? (a < b)
                     : (a[DWIDTH-1] != b[DWIDTH-1]) ? a[DWIDTH-1]
                                                    : (a[DWIDTH-2:0] < b[DWIDTH-2:0]);
    endfunction

    assign breq_o = (opcode_i == `B_TYPE) && (rs1_i == rs2_i);
    assign brlt_o = (opcode_i == `B_TYPE) &&
                    branch_less(rs1_i, rs2_i, funct3_i inside {`F3_BLTU, `F3_BGEU});

endmodule : branch_control
