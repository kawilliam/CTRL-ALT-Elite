/*
 * Module: fetch
 *
 * Description: Fetch stage, holds the PC
 *
 * Inputs:
 * 1) clk
 * 2) rst signal
 * 3) next program counter next_pc_i (jump target or current PC)
 * 4) program counter enable pc_en_i (0 = stall)
 * 5) taken branch or jump jump_branch_i
 * Outputs:
 * 1) AWIDTH wide program counter pc_o
 */
`include "constants.svh"

module fetch #(
    parameter int DWIDTH=32,
    parameter int AWIDTH=32,
    parameter int BASEADDR=`BASE_ADDR
    )(
	// inputs
	input logic clk,
	input logic rst,
    input logic [AWIDTH - 1:0] next_pc_i,
    input logic pc_en_i,
    input logic jump_branch_i,
	// outputs	
	output logic [AWIDTH - 1:0] pc_o
);

    logic [AWIDTH - 1:0] pc;
    assign pc_o = (rst) ? '0 : pc;

    // next_pc_i is the target on a jump, otherwise it's the current PC so add 4.
    // PC doesn't change on a stall.
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            pc <= BASEADDR;
        end
        else if (pc_en_i) begin
            if (jump_branch_i) begin
                pc <= next_pc_i;
            end
            else begin
                pc <= next_pc_i + `PC_INCR;
            end
        end
    end

endmodule : fetch
				

