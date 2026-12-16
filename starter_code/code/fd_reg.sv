/*
 * Module: fd_reg
 *
 * Description: F/D stage pipeline register. pred_npc and ras_ptr carry the
 *              fetch prediction and RAS checkpoint into decode.
 *
 * Inputs:
 * 1) clk
 * 2) rst signal
 * 3) instruction insn_i
 * 4) program counter pc_i
 * 5) flush signal flush_i
 * 6) stall signal stall_i
 * 7) predicted next program counter pred_npc_i
 * 8) RAS checkpoint pointer ras_ptr_i
 * Outputs:
 * 1) AWIDTH wide program counter pc_o
 * 2) DWIDTH wide instruction insn_o
 * 3) AWIDTH wide predicted next program counter pred_npc_o
 * 4) RAS checkpoint pointer ras_ptr_o
 */

 `include "constants.svh"

module fd_reg #(
  parameter int DWIDTH=32,
  parameter int AWIDTH=32,
  parameter int RAS_PTR_BITS=4
)(
    // inputs
    input logic clk,
    input logic rst,
    input logic [DWIDTH-1:0] insn_i,
    input logic [AWIDTH-1:0] pc_i,
    input logic flush_i,
    input logic stall_i,
    input logic [AWIDTH-1:0] pred_npc_i, // next PC fetch predicted for this instruction
    input logic [RAS_PTR_BITS-1:0] ras_ptr_i,


  // outputs
  output logic [AWIDTH-1:0] pc_o,
  output logic [DWIDTH-1:0] insn_o,
  output logic [AWIDTH-1:0] pred_npc_o,
  output logic [RAS_PTR_BITS-1:0] ras_ptr_o
);
  always_ff @(posedge clk or posedge rst) begin
    if (rst) begin
      pc_o <= '0;
      insn_o <= `NOP;
      pred_npc_o <= '0;
      ras_ptr_o <= '0;
    end else if (flush_i) begin
      pc_o <= '0;
      insn_o <= `NOP;
      pred_npc_o <= '0;
      ras_ptr_o <= '0;
    end else if (!stall_i) begin
      pc_o <= pc_i;
      insn_o <= insn_i;
      pred_npc_o <= pred_npc_i;
      ras_ptr_o <= ras_ptr_i;
    end
  end

endmodule : fd_reg
