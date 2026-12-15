/*
 * Module: alu
 *
 * Description: ALU implementation for execute stage.
 *
 * Inputs:
 * 1) 32-bit PC pc_i
 * 2) 32-bit rs1 data rs1_i
 * 3) 32-bit rs2 data rs2_i
 * 4) 3-bit funct3 funct3_i
 * 5) 7-bit funct7 funct7_i
 *
 * Outputs:
 * 1) 32-bit result of ALU res_o
 * 2) 1-bit branch taken signal brtaken_o
 */

`include "constants.svh"

module alu #(
    parameter int DWIDTH=32,
    parameter int AWIDTH=32
)(
    input logic [AWIDTH-1:0] pc_i,
    input logic [DWIDTH-1:0] rs1_i,
    input logic [DWIDTH-1:0] rs2_i,
    input logic [2:0] funct3_i,
    input logic [6:0] funct7_i,
    input logic [6:0] opcode_i,
    input logic [DWIDTH-1:0] imm_i,
    input logic [3:0] alusel_i,
    output logic [DWIDTH-1:0] res_o,
    output logic brtaken_o
);
    // Signals for branch control signals
    logic breq, brlt;

    /*
     * Instantiation of branch control module
     * This made more sense to me, so we instantiated it here.
     */
    branch_control #(
        .DWIDTH(DWIDTH)
    ) bc (
        .opcode_i(opcode_i),
        .funct3_i(funct3_i),
        .rs1_i(rs1_i),
        .rs2_i(rs2_i),
        .breq_o(breq),
        .brlt_o(brlt)
    );

    // Branch decision from the comparator flags, 0 for anything but a branch
    function automatic logic branch_taken(input logic [2:0] funct3, input logic eq, input logic lt);
        case (funct3)
            `F3_BEQ:           branch_taken = eq;
            `F3_BNE:           branch_taken = !eq;
            `F3_BLT, `F3_BLTU: branch_taken = lt;
            `F3_BGE, `F3_BGEU: branch_taken = !lt;
            default:           branch_taken = 1'b0;
        endcase
    endfunction

    assign brtaken_o = (opcode_i == `B_TYPE) && branch_taken(funct3_i, breq, brlt);

    // Adder operands: branch, jal and auipc add to the PC, the rest add to rs1.
    // Only R-type adds rs2, every other format adds the immediate.
    logic pc_relative;              // the add is relative to the PC
    logic [DWIDTH-1:0] add_a;       // adder operand A
    logic [DWIDTH-1:0] add_b;       // adder operand B
    logic [DWIDTH-1:0] sum;         // adder result
    assign pc_relative = opcode_i inside {`B_TYPE, `J_TYPE, `U_TYPE_AUIPC};
    assign add_a = pc_relative ? pc_i : rs1_i;
    assign add_b = (opcode_i == `R_TYPE) ? rs2_i : imm_i;
    assign sum = add_a + add_b;

    // ALU result for the selected operation
    function automatic logic [DWIDTH-1:0] alu_result(input logic [3:0] sel,
                                                     input logic jalr,
                                                     input logic [DWIDTH-1:0] a,
                                                     input logic [DWIDTH-1:0] b,
                                                     input logic [DWIDTH-1:0] add_sum);
        case (sel)
            `ALU_ADD: alu_result = jalr ? (add_sum & `JALR_MASK) : add_sum;
            `ALU_SUB: alu_result = a - b;
            `ALU_AND: alu_result = a & b;
            `ALU_OR:  alu_result = a | b;
            `ALU_XOR: alu_result = a ^ b;
            `ALU_SLL: alu_result = a << b[4:0];
            `ALU_SRL: alu_result = a >> b[4:0];
            `ALU_SRA: alu_result = $signed(a) >>> b[4:0];
            `ALU_SLT:  alu_result = DWIDTH'($signed(a) < $signed(b));
            `ALU_SLTU: alu_result = DWIDTH'(a < b);
            default: alu_result = '0;
        endcase
    endfunction

    assign res_o = alu_result(alusel_i, opcode_i == `I_TYPE_JALR, rs1_i, rs2_i, sum);
endmodule : alu
