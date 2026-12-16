/*
 * Module: pre_decode
 *
 * Description: Decode in the IF stage that simplifies the work of the 
 *              main decoder by computing branch/jump targets and
 *              classifies control flow instructions, and also does
 *              call/return classification and calculates the ra
 *
 * Inputs:
 * 1) instruction insn_i
 * 2) program counter pc_i
 * 3) valid instruction signal is_insn_i
 * Outputs:
 * 1) target address target_o
 * 2) return address ra_o
 * 3) control flow instruction type cfit_o
 * 4) valid signal for call is_call_o
 * 5) valid signal for return is_ret_o
 * 6) valid signal for redirect is_redir_o
 */

 `include "constants.svh"

module pre_decode 
   import frontend_pkg::*;
#(
   parameter int DWIDTH=32,
   parameter int AWIDTH=32
   )(
   // inputs
   input logic [DWIDTH-1:0] insn_i,
   input logic [AWIDTH-1:0] pc_i,
   input logic is_insn_i,

   // outputs
   output logic [AWIDTH-1:0] target_o,
   output logic [AWIDTH-1:0] ra_o,
   output cfi_t cfit_o, 
   output logic is_call_o,
   output logic is_ret_o,
   output logic is_redir_o
);
   // Instruction type, all 0 when the fetched instruction is not valid
   logic is_jalr;          // fetched instruction is a jalr
   logic is_jal;           // fetched instruction is a jal
   logic is_branch;        // fetched instruction is a branch
   assign is_jalr = is_insn_i && (`OPCODE == `I_TYPE_JALR);
   assign is_jal = is_insn_i && (`OPCODE == `J_TYPE);
   assign is_branch = is_insn_i && (`OPCODE == `B_TYPE);

   // x1 and x5 are the link registers: a jump that writes one is a call, and
   // a jalr that reads one and writes nothing is a return
   logic rd_is_link;       // destination is x1 or x5
   logic rs1_is_link;      // source is x1 or x5
   assign rd_is_link = `RD inside {`REG_RA, `REG_T0};
   assign rs1_is_link = `RS1 inside {`REG_RA, `REG_T0};
   assign is_call_o = (is_jal || is_jalr) && rd_is_link;
   assign is_ret_o = is_jalr && (`RD == `REG_ZERO) && rs1_is_link;

   // Only a jal always redirects fetch
   assign is_redir_o = is_jal;
   assign ra_o = is_insn_i ? (pc_i + `PC_INCR) : '0;

   // Targets that are known in fetch. The target of a jalr depends on rs1
   // Sign-extend a 13-bit B offset or a 21-bit J offset.
   function automatic logic [AWIDTH-1:0] sext13(input logic [12:0] field);
       sext13 = {{(AWIDTH-13){field[12]}}, field};
   endfunction

   function automatic logic [AWIDTH-1:0] sext21(input logic [20:0] field);
       sext21 = {{(AWIDTH-21){field[20]}}, field};
   endfunction

   // Branch/jump target: PC + offset.
   assign target_o = is_jal    ? (pc_i + sext21({`JTYPE_IMM, 1'b0})) :
                     is_branch ? (pc_i + sext13({`BTYPE_IMM, 1'b0})) :
                                 '0;

   // Control flow type
   assign cfit_o = is_jal    ? CFI_JAL :
                   is_jalr   ? CFI_JALR :
                   is_branch ? CFI_BRANCH :
                               CFI_NONE;

   // Simulation-only checks.
   `ifndef SYNTHESIS
   always_comb begin
       assert (!(is_redir_o && !is_jal)) else $error("pre_decode: only jal redirects");
       assert (!(cfit_o != CFI_NONE && !is_insn_i)) else $error("pre_decode: cfi on invalid insn");
   end
   `endif

endmodule : pre_decode
