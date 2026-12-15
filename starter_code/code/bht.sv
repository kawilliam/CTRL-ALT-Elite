/*
 * Module: bht
 *
 * Description: Branch history table, 2-way set-associative with LRU replacement.
 *              One 2-bit saturating counter per way. INDEX_BITS sets the total
 *              number of counters (2^INDEX_BITS), split into 2^(INDEX_BITS-1)
 *              sets of 2 ways.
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
    parameter int INDEX_BITS = `BHT_INDEX_BITS   // 2^8 = 256 counters in total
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
    localparam int SET_BITS = INDEX_BITS - 1;
    localparam int SETS = 1 << SET_BITS;
    localparam int TAG_BITS = `BHT_TAG_BITS;

    logic [TAG_BITS-1:0] tags [SETS][`BHT_WAYS];  // upper PC bits of the stored PC
    logic valid [SETS][`BHT_WAYS];                // way has been written
    logic [1:0] states [SETS][`BHT_WAYS];         // state register: one 2-bit counter per way
    logic lru [SETS];                     // way to replace next in each set
    logic [SET_BITS-1:0] rd_set;          // set read by fetch
    logic [SET_BITS-1:0] wr_set;          // set trained by execute
    logic [1:0] cur_state;                // state of the counter being trained
    logic [1:0] next_state;               // its next state

    // Set number for a PC: bits [SET_BITS+1:2], i.e. PC[8:2] for 128 sets.
    // PC[1:0] is skipped because instructions are 4 bytes, so every PC ends in 00.
    // The tag is the 8 PC bits just above the set number.
    // Fetch and execute hold different instructions, so each gets its own set.
    assign rd_set = pc_i[SET_BITS+1:2];            // set fetch reads
    assign wr_set = update_pc_i[SET_BITS+1:2];     // set execute trains

    // Fetch: does either way of the set belong to this PC?
    logic rd_hit0, rd_hit1;   // per-way tag match for the fetch PC
    assign rd_hit0 = valid[rd_set][0] && (tags[rd_set][0] == pc_i[SET_BITS+2 +: TAG_BITS]);
    assign rd_hit1 = valid[rd_set][1] && (tags[rd_set][1] == pc_i[SET_BITS+2 +: TAG_BITS]);

    // Output logic: predict taken if the matching way's counter is in its taken half (top bit 1)
    assign taken_o = (rd_hit0 && states[rd_set][0][1]) ||
                     (rd_hit1 && states[rd_set][1][1]);

    // Execute: does either way of the set belong to the branch being trained?
    logic wr_hit0, wr_hit1;   // per-way tag match for the trained PC
    logic wr_way;                         // way that gets trained
    assign wr_hit0 = valid[wr_set][0] && (tags[wr_set][0] == update_pc_i[SET_BITS+2 +: TAG_BITS]);
    assign wr_hit1 = valid[wr_set][1] && (tags[wr_set][1] == update_pc_i[SET_BITS+2 +: TAG_BITS]);

    // Train the way that hits; on a miss, replace the least recently used way
    assign wr_way = wr_hit1 ? 1'b1 : wr_hit0 ? 1'b0 : lru[wr_set];

    // Next-state logic
    // On a miss the replaced way starts cold (strong not taken) and applies
    // only this branch's outcome, instead of evolving a counter that was
    // trained by someone else.
    assign cur_state = (wr_hit0 || wr_hit1) ? states[wr_set][wr_way] : `CTR_STRONG_NT;

    sat_counter_2bit ctr (
        .state_i(cur_state),
        .taken_i(update_taken_i),
        .next_state_o(next_state)
    );

    // State register: reset to strong not taken, advance when a branch is trained.
    // The trained way becomes the most recently used, so the other way is next to go.
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < SETS; i++) begin
                states[i] <= '{default: `CTR_STRONG_NT};
                tags[i]   <= '{default: '0};
                valid[i]  <= '{default: 1'b0};
                lru[i]    <= 1'b0;
            end
        end else if (update_i) begin
            states[wr_set][wr_way] <= next_state;
            tags[wr_set][wr_way]   <= update_pc_i[SET_BITS+2 +: TAG_BITS];
            valid[wr_set][wr_way]  <= 1'b1;
            lru[wr_set]            <= ~wr_way;
        end
    end

    // Simulation-only checks.
    `ifndef SYNTHESIS
    property p_no_dual_read_hit;
        @(posedge clk) disable iff (rst) !(rd_hit0 && rd_hit1);
    endproperty
    property p_no_dual_write_hit;
        @(posedge clk) disable iff (rst) !(wr_hit0 && wr_hit1);
    endproperty
    assert property (p_no_dual_read_hit) else $error("bht: two ways match one PC");
    assert property (p_no_dual_write_hit) else $error("bht: duplicate tags while training");
    `endif

endmodule : bht
