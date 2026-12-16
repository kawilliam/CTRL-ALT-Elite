/*
 * Module: control
 *
 * Description: This module sets the control bits (control path) based on the decoded
 * instruction. Note that this is part of the decode stage but housed in a separate
 * module for better readability, debug and design purposes.
 *
 * Inputs:
 * 1) DWIDTH instruction insn_i
 * 2) 7-bit opcode opcode_i
 * 3) 7-bit funct7 funct7_i
 * 4) 3-bit funct3 funct3_i
 *
 * Outputs:
 * 1) 1-bit PC select pcsel_o
 * 2) 1-bit Immediate select immsel_o
 * 3) 1-bit register write en regwren_o
 * 4) 1-bit rs1 select rs1sel_o
 * 5) 1-bit rs2 select rs2sel_o
 * 6) k-bit ALU select alusel_o
 * 7) 1-bit memory read en memren_o
 * 8) 1-bit memory write en memwren_o
 * 9) 2-bit writeback sel wbsel_o
 */

`include "constants.svh"

module control #(
	parameter int DWIDTH=32
)(
	// inputs
    input logic [DWIDTH-1:0] insn_i,
    input logic [6:0] opcode_i,
    input logic [6:0] funct7_i,
    input logic [2:0] funct3_i,

    // outputs
    output logic pcsel_o, // This is to determine whether to use PC + 4 or Jump
    output logic immsel_o, // Whether to use imm or reg val
    output logic regwren_o, // Reg write enable - whther to write to reg file
    output logic rs1sel_o, // ALU port A: 0 = rs1 register
    output logic rs2sel_o, // ALU port B: 0 = rs2 register, 1 = immediate
    output logic memren_o, // Whether to read from memory
    output logic memwren_o, // Whether to write to memory
    output logic [1:0] wbsel_o, // What to write to reg file - ALU res, mem data, pc+4, or imm
    output logic [3:0] alusel_o // Value drives operation done by ALU
);

assign memren_o = (opcode_i == `I_TYPE_L);
assign memwren_o = (opcode_i == `S_TYPE);
assign immsel_o = !(opcode_i == `R_TYPE);

/* Logic hole 4 (LH4): Complete the control path. This is a key logic module
                       that is crucial for correctness. Pay close attention to
                       this logic.
*/

// jal is resolved in fetch, so decode only selects the PC for jalr
logic is_jump;
assign is_jump = (opcode_i == `I_TYPE_JALR);


assign pcsel_o = is_jump;

assign regwren_o = (opcode_i == `R_TYPE)       || (opcode_i == `I_TYPE)       ||
                   (opcode_i == `I_TYPE_L)     || (opcode_i == `I_TYPE_JALR)  ||
                   (opcode_i == `U_TYPE_LUI)   || (opcode_i == `U_TYPE_AUIPC) ||
                   (opcode_i == `J_TYPE);
// ALU port A is always the rs1 register, auipc is handled explicitly inside the ALU
assign rs1sel_o = 1'b0;
// ALU port B takes the immediate for every format that has one. R-type needs the
assign rs2sel_o = !((opcode_i == `R_TYPE) || (opcode_i == `B_TYPE));

  // wbsel: what gets written to rd, alusel: what the ALU does
  // Loads/stores use ADD for the address (rs1 + imm)
  // Branches, jumps and auipc use ADD for the target (pc + imm, jalr is rs1 + imm)
  // jal/jalr write back pc + 4, lui writes the immediate so it skips the ALU
  // Stores and branches don't write a register so their wbsel doesn't matter
      // Writeback select from the opcode
    function automatic logic [1:0] writeback_sel(input logic [6:0] opcode);
        case (opcode)
            `I_TYPE_L:             writeback_sel = `WB_MEM;
            `I_TYPE_JALR, `J_TYPE: writeback_sel = `WB_PC4;
            `U_TYPE_LUI:           writeback_sel = `WB_IMM;
            default:               writeback_sel = `WB_ALU;
        endcase
    endfunction

    // ALU select from opcode, funct3 and funct7
    function automatic logic [3:0] alu_sel(input logic [6:0] opcode,
                                           input logic [2:0] funct3,
                                           input logic [6:0] funct7);
        case (opcode)
            `R_TYPE: begin
                case (funct3)
                    `F3_ADD:    alu_sel = (funct7 == `F7_SUB) ? `ALU_SUB : `ALU_ADD;
                    `F3_SLEFT:  alu_sel = `ALU_SLL;
                    `F3_SLT:    alu_sel = `ALU_SLT;
                    `F3_SLTU:   alu_sel = `ALU_SLTU;
                    `F3_XOR:    alu_sel = `ALU_XOR;
                    `F3_SRIGHT: alu_sel = (funct7 == `F7_SRA) ? `ALU_SRA : `ALU_SRL;
                    `F3_OR:     alu_sel = `ALU_OR;
                    `F3_AND:    alu_sel = `ALU_AND;
                    default:    alu_sel = `ALU_NOP;
                endcase
            end
            `I_TYPE: begin
                case (funct3)
                    // no subi, so funct7 isn't checked
                    `F3_ADD:    alu_sel = `ALU_ADD;
                    `F3_SLEFT:  alu_sel = `ALU_SLL;
                    `F3_SLT:    alu_sel = `ALU_SLT;
                    `F3_SLTU:   alu_sel = `ALU_SLTU;
                    `F3_XOR:    alu_sel = `ALU_XOR;
                    `F3_SRIGHT: alu_sel = (funct7 == `F7_SRA) ? `ALU_SRA : `ALU_SRL;
                    `F3_OR:     alu_sel = `ALU_OR;
                    `F3_AND:    alu_sel = `ALU_AND;
                    default:    alu_sel = `ALU_NOP;
                endcase
            end
            `U_TYPE_AUIPC: alu_sel = `ALU_ADD;
            `I_TYPE_L:     alu_sel = `ALU_ADD;
            `S_TYPE:       alu_sel = `ALU_ADD;
            `B_TYPE:       alu_sel = `ALU_ADD;
            `I_TYPE_JALR:  alu_sel = `ALU_ADD;
            `J_TYPE:       alu_sel = `ALU_ADD;
            default:       alu_sel = `ALU_NOP;
        endcase
    endfunction

    assign wbsel_o = writeback_sel(opcode_i);
    assign alusel_o = alu_sel(opcode_i, funct3_i, funct7_i);

endmodule : control


