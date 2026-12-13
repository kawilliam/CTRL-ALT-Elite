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
    parameter int DEPTH = 8,
    parameter int SPILL_PAGES = 3,
    parameter int MAX_DEPTH = DEPTH * (SPILL_PAGES + 1),
    parameter int PTR_BITS = $clog2(MAX_DEPTH + 1)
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
    localparam int IDX_BITS = (DEPTH > 1) ? $clog2(DEPTH) : 1;
    localparam int CNT_BITS = $clog2(DEPTH + 1);
    localparam int PAGE_BITS = (SPILL_PAGES > 0) ? $clog2(SPILL_PAGES + 1) : 1;
    localparam int PAGE_IDX_BITS = (SPILL_PAGES > 1) ? $clog2(SPILL_PAGES) : 1;
    localparam int SPILL_SLOTS = (SPILL_PAGES > 0) ? SPILL_PAGES : 1;
    localparam int SPILL_CAP = SPILL_PAGES * DEPTH;
    localparam bit DEPTH_POW2 = (DEPTH > 0) && ((DEPTH & (DEPTH - 1)) == 0);

    logic [AWIDTH-1:0] stack [DEPTH];
    logic [AWIDTH-1:0] spill_mem [SPILL_SLOTS][DEPTH];
    logic [CNT_BITS-1:0] count;
    logic [PAGE_BITS-1:0] spill_count;

    logic [IDX_BITS-1:0] top_idx;
    logic [IDX_BITS-1:0] push_idx;
    logic [PAGE_IDX_BITS-1:0] top_page_idx;
    logic [PAGE_IDX_BITS-1:0] spill_wr_idx;
    logic [PTR_BITS-1:0] total_count;

    logic [PAGE_BITS-1:0] rstr_spill_count;
    logic [CNT_BITS-1:0] rstr_count;
    logic [PAGE_IDX_BITS-1:0] rstr_page_idx;

    assign em_flag_o = (count == '0) && (spill_count == '0);
    assign total_count = PTR_BITS'(spill_count) * PTR_BITS'(DEPTH) + PTR_BITS'(count);
    assign ptr_o = total_count;
    assign top_idx = IDX_BITS'(count - 1'b1);
    assign push_idx = IDX_BITS'(count);
    assign top_page_idx = PAGE_IDX_BITS'(spill_count - 1'b1);
    assign spill_wr_idx = PAGE_IDX_BITS'(spill_count);
    assign target_o = em_flag_o ? '0
                    : (count == '0) ? spill_mem[top_page_idx][DEPTH - 1]
                    : stack[top_idx];

    always_comb begin
        if (SPILL_PAGES == 0) begin
            rstr_spill_count = '0;
            rstr_count = (rstr_ptr_i >= PTR_BITS'(DEPTH))
                       ? CNT_BITS'(DEPTH)
                       : CNT_BITS'(rstr_ptr_i);
        end else if (rstr_ptr_i >= PTR_BITS'(SPILL_CAP)) begin
            rstr_spill_count = PAGE_BITS'(SPILL_PAGES);
            rstr_count = (rstr_ptr_i >= PTR_BITS'(MAX_DEPTH))
                       ? CNT_BITS'(DEPTH)
                       : CNT_BITS'(rstr_ptr_i - PTR_BITS'(SPILL_CAP));
        end else if (DEPTH == 1) begin
            rstr_spill_count = PAGE_BITS'(rstr_ptr_i);
            rstr_count = '0;
        end else if (DEPTH_POW2) begin
            rstr_spill_count = PAGE_BITS'(rstr_ptr_i >> IDX_BITS);
            rstr_count = CNT_BITS'(rstr_ptr_i[IDX_BITS-1:0]);
        end else begin
            rstr_spill_count = PAGE_BITS'(rstr_ptr_i / PTR_BITS'(DEPTH));
            rstr_count = CNT_BITS'(rstr_ptr_i % PTR_BITS'(DEPTH));
        end
    end
    assign rstr_page_idx = PAGE_IDX_BITS'(rstr_spill_count);

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            count <= '0;
            spill_count <= '0;
            for (int i = 0; i < DEPTH; i++) begin
                stack[i] <= '0;
            end
            for (int p = 0; p < SPILL_SLOTS; p++) begin
                for (int i = 0; i < DEPTH; i++) begin
                    spill_mem[p][i] <= '0;
                end
            end
        end else if (rstr_en_i) begin
            count <= rstr_count;
            spill_count <= rstr_spill_count;
            if ((SPILL_PAGES > 0) && (rstr_spill_count < spill_count) && (rstr_count != '0)) begin
                for (int i = 0; i < DEPTH; i++) begin
                    stack[i] <= spill_mem[rstr_page_idx][i];
                end
            end
        end else begin
            if (pop_en_i && !em_flag_o && !push_en_i) begin
                if (count != '0) begin
                    count <= count - 1'b1;
                end else if (SPILL_PAGES > 0) begin
                    for (int i = 0; i < DEPTH; i++) begin
                        stack[i] <= spill_mem[top_page_idx][i];
                    end
                    count <= CNT_BITS'(DEPTH - 1);
                    spill_count <= spill_count - 1'b1;
                end
            end else if (push_en_i && pop_en_i && !em_flag_o) begin
                if (count != '0) begin
                    stack[top_idx] <= push_a_i;
                end else if (SPILL_PAGES > 0) begin
                    spill_mem[top_page_idx][DEPTH - 1] <= push_a_i;
                end
            end else if (push_en_i && !pop_en_i) begin
                if ((SPILL_PAGES > 0) && (count == CNT_BITS'(DEPTH - 1)) && (spill_count < PAGE_BITS'(SPILL_PAGES))) begin
                    for (int i = 0; i < DEPTH - 1; i++) begin
                        spill_mem[spill_wr_idx][i] <= stack[i];
                    end
                    spill_mem[spill_wr_idx][DEPTH - 1] <= push_a_i;
                    spill_count <= spill_count + 1'b1;
                    count <= '0;
                end else if (count != CNT_BITS'(DEPTH)) begin
                    stack[push_idx] <= push_a_i;
                    count <= count + 1'b1;
                end
            end
        end
    end

endmodule : ras
