/*
 * Module: igen
 *
 * Description: Immediate value generator
 */
/*
 * Module: igen
 *
 * Description: Immediate value generator
 *
 * Inputs:
 * 1) opcode opcode_i
 * 2) input instruction insn_i
 * Outputs:
 * 2) 32-bit immediate value imm_o
 */
`include "constants.svh"
module igen #(
    parameter int DWIDTH=32
    )(
    input logic [6:0] opcode_i,
    input logic [DWIDTH-1:0] insn_i,
    output logic [DWIDTH-1:0] imm_o
);

  // Each format scatters its immediate differently, all are sign extended
  always_comb begin
    case (opcode_i)
      `I_TYPE, `I_TYPE_L, `I_TYPE_JALR: imm_o = {{20{insn_i[31]}}, `ITYPE_IMM};
      `S_TYPE:                          imm_o = {{20{insn_i[31]}}, `STYPE_IMM};
      `B_TYPE:                          imm_o = {{19{insn_i[31]}}, `BTYPE_IMM, 1'b0};
      `U_TYPE_LUI, `U_TYPE_AUIPC:       imm_o = `UTYPE_IMM;
      `J_TYPE:                          imm_o = {{11{insn_i[31]}}, `JTYPE_IMM, 1'b0};
      default:                          imm_o = '0;
    endcase
  end

endmodule : igen
