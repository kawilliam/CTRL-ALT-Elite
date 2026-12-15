/*
 * Module: decode
 *
 * Description: Decode stage
 *
 * Inputs:
 * 1) clk
 * 2) rst signal
 * 3) instruction insn_i
 * 4) program counter pc_i
 * Outputs:
 * 1) AWIDTH wide program counter pc_o
 * 2) DWIDTH wide instruction output insn_o
 * 3) 5-bit wide destination register ID rd_o
 * 4) 5-bit wide source 1 register ID rs1_o
 * 5) 5-bit wide source 2 register ID rs2_o
 * 6) 7-bit wide funct7 funct7_o
 * 7) 3-bit wide funct3 funct3_o
 * 8) 32-bit wide immediate imm_o
 * 9) 5-bit wide shift amount shamt_o
 * 10) 7-bit width opcode_o
 */

`include "constants.svh"

module decode #(
    parameter int DWIDTH=32,
    parameter int AWIDTH=32
)(
	// inputs
	input logic clk,
	input logic rst,
	input logic [DWIDTH-1:0] insn_i,
	input logic [AWIDTH-1:0] pc_i,

  // outputs
  output logic [AWIDTH-1:0] pc_o,
  output logic [DWIDTH-1:0] insn_o,
  output logic [6:0] opcode_o,
  output logic [4:0] rd_o,
  output logic [4:0] rs1_o,
  output logic [4:0] rs2_o,
  output logic [6:0] funct7_o,
  output logic [2:0] funct3_o
);

    logic has_rd;                   // format writes a destination register
    logic has_rs1;                  // format reads source register 1
    logic has_rs2;                  // format reads source register 2

    assign has_rd = !(`OPCODE inside {`S_TYPE, `B_TYPE});
    assign has_rs1 = !(`OPCODE inside {`U_TYPE_AUIPC, `U_TYPE_LUI, `J_TYPE});
    assign has_rs2 = `OPCODE inside {`R_TYPE, `S_TYPE, `B_TYPE};

    // Register fields a format does not use read as x0, so they never match
    // in the hazard and forwarding checks
    assign rd_o = has_rd ? `RD : `REG_ZERO;
    assign rs1_o = has_rs1 ? `RS1 : `REG_ZERO;
    assign rs2_o = has_rs2 ? `RS2 : `REG_ZERO;

    assign opcode_o = `OPCODE;
    assign funct3_o = `FUNCT3;
    assign funct7_o = `FUNCT7;

    // Passed through to the next stage
    assign pc_o = pc_i;
    assign insn_o = insn_i;

endmodule : decode
