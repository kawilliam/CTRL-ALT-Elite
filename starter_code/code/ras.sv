/*
 * Module: ras (Return Address Stack)
 *
 * Why this exists:
 *   Function returns (jalr to a link register) are hard for a BTB alone:
 *   the same return site can jump to many different callers. A small LIFO
 *   of return PCs, pushed on calls and popped on returns, predicts the
 *   right target for nested call/return pairs.
 *
 *   Fetch pushes and pops speculatively. When the pipeline redirects
 *   (mispredict or decode flush), restore_en_i rewinds occupancy to a
 *   checkpointed pointer so wrong-path updates do not corrupt later
 *   predictions. Occupancy saturates at DEPTH: dropping overflow keeps
 *   older entries intact so a pointer-only restore remains correct.
 *
 * Inputs:
 *   clk, rst
 *   push_en_i / push_addr_i  — call: push return address
 *   pop_en_i                 — return: discard top entry
 *   restore_en_i / restore_ptr_i — rewind occupancy to a checkpoint
 *
 * Outputs:
 *   predicted_target_o — current top (0 if empty)
 *   empty_o            — no valid return address
 *   occupancy_o        — entry count (checkpoint value for restore)
 */

`include "constants.svh"

module ras #(
    parameter int DWIDTH = 32,
    parameter int AWIDTH = 32,
    parameter int DEPTH = `RAS_DEPTH,
    parameter int PTR_BITS = $clog2(DEPTH + 1)
)(
    input  logic                  clk,
    input  logic                  rst,

    input  logic                  push_en_i,
    input  logic [AWIDTH-1:0]     push_addr_i,
    input  logic                  pop_en_i,

    input  logic                  restore_en_i,
    input  logic [PTR_BITS-1:0]   restore_ptr_i,

    output logic [AWIDTH-1:0]     predicted_target_o,
    output logic                  empty_o,
    output logic [PTR_BITS-1:0]   occupancy_o
);
    localparam int IDX_BITS = $clog2(DEPTH);

    logic [AWIDTH-1:0] return_stack [DEPTH];
    logic [PTR_BITS-1:0] occupancy;           // valid entries: 0 .. DEPTH
    logic [IDX_BITS-1:0] top_index;           // index of current top
    logic [IDX_BITS-1:0] push_index;          // index written by a new push

    assign empty_o            = (occupancy == '0); // empty flag to indicate if the stack is empty (for waveform visualization)
    assign occupancy_o        = occupancy; // occupancy output to indicate the number of valid entries in the stack (for waveform visualization)
    assign top_index          = IDX_BITS'(occupancy - 1'b1);
    assign push_index         = IDX_BITS'(occupancy);
    assign predicted_target_o = empty_o ? '0 : return_stack[top_index];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            occupancy <= '0;
            for (int i = 0; i < DEPTH; i++) begin // initialize the return stack to all zeros
                return_stack[i] <= '0;
            end
        end else if (restore_en_i) begin
            // Checkpoint restore wins over push/pop in the same cycle.
            occupancy <= restore_ptr_i;
        end else begin
            // Pop alone: drop the top return address.
            if (pop_en_i && !empty_o && !push_en_i) begin
                occupancy <= occupancy - 1'b1;
            // Call and return in the same cycle: replace the top in place.
            end else if (push_en_i && pop_en_i && !empty_o) begin
                return_stack[top_index] <= push_addr_i;
            // Push alone: grow if there is room; saturate (drop) when full.
            end else if (push_en_i && !pop_en_i) begin
                if (occupancy != DEPTH[PTR_BITS-1:0]) begin
                    return_stack[push_index] <= push_addr_i;
                    occupancy <= occupancy + 1'b1;
                end
            end
        end
    end

    // Assertion to check if the occupancy does not exceed the DEPTH
    `ifndef SYNTHESIS
    property p_occupancy_in_range;
        @(posedge clk) disable iff (rst) occupancy <= PTR_BITS'(DEPTH);
    endproperty
    assert property (p_occupancy_in_range)
        else $error("ras: occupancy exceeds DEPTH");
    `endif

endmodule : ras
