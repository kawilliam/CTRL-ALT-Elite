/*
 * Module: bht
 *
 * Description: TODO: ADD
 *
 * Inputs:
 * 1) clk
 * 2) rst signal
 * 3) fetch program counter pc_i
 * 4) update enable update_i (a conditional branch is in execute)
 * 5) program counter of that branch update_pc_i
 * 6) its real outcome update_taken_i
 * Outputs:
 * 1) predicted direction taken_o
 */

`include "constants.svh"

module bht #(
    parameter int AWIDTH = 32,
    parameter int INDEX_BITS = 6,         // 2^6 = 64 counters
    parameter int CTR_BITS = 2            // 2 or 3-bit saturating counters
)(
    // inputs
    input logic clk,
    input logic rst,
    input logic [AWIDTH-1:0] pc_i,
    input logic update_i,
    input logic [AWIDTH-1:0] update_pc_i,
    input logic update_taken_i,

    // outputs
    output logic taken_o
);
    localparam int ENTRIES = 1 << INDEX_BITS;
    localparam int TAG_BITS = 8;

    logic [TAG_BITS-1:0] tags [ENTRIES];  // upper PC bits of the stored PC
    logic valid [ENTRIES];                // entry has been written
    logic [CTR_BITS-1:0] states [ENTRIES];// state register: one FSM per entry
    logic [INDEX_BITS-1:0] rd_idx;        // entry read by fetch
    logic [INDEX_BITS-1:0] wr_idx;        // entry trained by execute
    logic [CTR_BITS-1:0] cur_state;       // state of the FSM being trained
    logic [CTR_BITS-1:0] next_state;      // its next state
    logic tag_match;

    // Entry number for a PC: bits [INDEX_BITS+1:2], i.e. PC[7:2] for 64 entries.
    // PC[1:0] is skipped because instructions are 4 bytes, so every PC ends in 00.
    // PCs 256 bytes apart have the same PC[7:2] and share an entry (no tag).
    // Fetch and execute hold different instructions, so each gets its own index.
    assign rd_idx = pc_i[INDEX_BITS+1:2];          // entry fetch reads
    assign wr_idx = update_pc_i[INDEX_BITS+1:2];   // entry execute trains
    
    
    assign tag_match = valid[rd_idx] && (tags[rd_idx] == pc_i[INDEX_BITS+2 +: TAG_BITS]);

    // Output logic: predict taken in the taken half of the states (top bit is 1)
    // Predict taken only if the entry belongs to this PC AND its counter says taken
    assign taken_o = tag_match && states[rd_idx][CTR_BITS-1];

    // Does the entry being trained belong to this branch?
    logic wr_tag_match;
    assign wr_tag_match = valid[wr_idx] &&
                          (tags[wr_idx] == update_pc_i[INDEX_BITS+2 +: TAG_BITS]);

    // Next-state logic
    // If a different branch owns this entry, start cold (strong not taken) and
    // apply only this branch's outcome, instead of evolving a counter that
    // was trained by someone else.
    assign cur_state = wr_tag_match ? states[wr_idx] : '0;

    generate
        if (CTR_BITS == 3) begin : g_ctr
            sat_counter_3bit ctr (.state_i(cur_state), .taken_i(update_taken_i), .next_state_o(next_state));
        end else begin : g_ctr
            sat_counter_2bit ctr (.state_i(cur_state), .taken_i(update_taken_i), .next_state_o(next_state));
        end
    endgenerate

    // State register: reset to strong not taken, advance when a branch is trained
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < ENTRIES; i++) begin
                states[i] <= '0;
                valid[i]  <= 1'b0;
            end
        end else if (update_i) begin
            states[wr_idx] <= next_state;
            tags[wr_idx]   <= update_pc_i[INDEX_BITS+2 +: TAG_BITS];
            valid[wr_idx]  <= 1'b1;
        end
    end

endmodule : bht
