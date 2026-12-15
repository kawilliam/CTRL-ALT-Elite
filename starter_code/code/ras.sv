/*
 * Module: ras
 *
 * Description: Stores the return addresses of called functions and predicts when they will be used
 *
 * Inputs:
 * 1) system clock clk
 * 2) reset rst
 * 3) push enable signal push_en_i
 * 4) push address push_a_i
 * 5) pop enable signal pop_en_i
 * 6) restore enable signal rstr_en_i
 * 7) restore enable pointer rstr_ptr_i
 * Outputs:
 * 1) predicted target address target_o
 * 2) empty stack signal em_flag_o
 * 3) stack occupancy pointer ptr_o (for mispredict checkpoint)
 */

`include "constants.svh"

module ras #(
    parameter int DWIDTH = 32,
    parameter int AWIDTH = 32,
    parameter int DEPTH = `RAS_DEPTH,
    parameter int PTR_BITS = $clog2(DEPTH + 1)
)(
    // inputs
    input logic clk,
    input logic rst,
    input logic push_en_i,
    input logic [AWIDTH-1:0] push_a_i,
    input logic pop_en_i,
    input logic rstr_en_i,
    input logic [PTR_BITS-1:0] rstr_ptr_i,

    // outputs
    output logic [AWIDTH-1:0] target_o,
    output logic em_flag_o,
    output logic [PTR_BITS-1:0] ptr_o
);
    localparam int IDX_BITS = $clog2(DEPTH);

    logic [AWIDTH-1:0] stack [DEPTH];     // stored return addresses
    logic [PTR_BITS-1:0] count;           // number of valid entries (0..DEPTH)
    logic [IDX_BITS-1:0] top_idx;         // entry read by a pop/lookup
    logic [IDX_BITS-1:0] push_idx;        // entry written by a push
    logic pop_do;                         // pop only, stack non-empty
    logic push_pop_do;                    // simultaneous push and pop
    logic push_do;                        // push only, stack not full

    assign em_flag_o = (count == '0);
    assign ptr_o = count;
    assign top_idx = IDX_BITS'(count - 1'b1);
    assign push_idx = IDX_BITS'(count);
    assign target_o = em_flag_o ? '0 : stack[top_idx];

    // Push/pop enables
    assign pop_do = pop_en_i && !em_flag_o && !push_en_i;
    assign push_pop_do = push_en_i && pop_en_i && !em_flag_o;
    assign push_do = push_en_i && !pop_en_i && (count != DEPTH[PTR_BITS-1:0]);

    // Occupancy register
    always_ff @(posedge clk or posedge rst) begin
        if (rst)            count <= '0;
        else if (rstr_en_i) count <= rstr_ptr_i;
        else if (pop_do)    count <= count - 1'b1;
        else if (push_do)   count <= count + 1'b1;
    end

    // Stack storage
    always_ff @(posedge clk or posedge rst) begin
        if (rst)
            for (int i = 0; i < DEPTH; i++) stack[i] <= '0;
        else if (push_pop_do)
            stack[top_idx] <= push_a_i;
        else if (push_do)
            stack[push_idx] <= push_a_i;
    end

    // Simulation-only checks
    `ifndef SYNTHESIS
    property p_count_in_range;
        @(posedge clk) disable iff (rst) count <= PTR_BITS'(DEPTH);
    endproperty
    assert property (p_count_in_range) else $error("ras: count exceeds DEPTH");
    `endif

endmodule : ras
