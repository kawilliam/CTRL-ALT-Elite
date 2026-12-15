/*
 * Module: btb
 *
 * Description: Fully associative branch target buffer. Every entry holds
 * a full PC tag (PC[AWIDTH-1:2]) and the target that PC jumped to; a PC
 * can be stored in any entry. A lookup compares pc_i against all entries
 * at once. An update for a PC that is already stored overwrites that
 * entry's target; otherwise it takes the entry the round-robin (FIFO)
 * pointer names, and the pointer moves on to the next entry.
 *
 * Inputs:
 * 1) clk
 * 2) rst signal
 * 3) fetch program counter pc_i
 * 4) write enable update_i
 * 5) program counter to store update_pc_i
 * 6) its real target update_target_i
 * Outputs:
 * 1) tag match hit_o
 * 2) stored target target_o (only meaningful when hit_o)
 */

`include "constants.svh"

module btb #(
    parameter int AWIDTH = 32,
    parameter int ENTRIES = `BTB_ENTRIES   // any number >= 1
)(
    // inputs
    input logic clk,
    input logic rst,
    input logic [AWIDTH-1:0] pc_i,
    input logic update_i,
    input logic [AWIDTH-1:0] update_pc_i,
    input logic [AWIDTH-1:0] update_target_i,

    // outputs
    output logic hit_o,
    output logic [AWIDTH-1:0] target_o
);
    localparam int TAG_BITS = AWIDTH - 2;
    localparam int PTR_BITS = (ENTRIES > 1) ? $clog2(ENTRIES) : 1;

    logic valid [ENTRIES];                // entry has been written
    logic [TAG_BITS-1:0] tags [ENTRIES];  // PC[AWIDTH-1:2] of the stored PC
    logic [AWIDTH-1:0] targets [ENTRIES]; // where that PC went
    logic [PTR_BITS-1:0] victim;          // entry the next new PC replaces

    logic [ENTRIES-1:0] rd_match;         // entries that hold pc_i
    logic [ENTRIES-1:0] wr_match;         // entries that hold update_pc_i
    logic wr_hit;                         // update_pc_i is already stored
    logic [PTR_BITS-1:0] wr_hit_idx;      // ...in this entry
    logic [PTR_BITS-1:0] wr_idx;          // entry written by execute

    // Compare both PCs against every entry. Tags are unique (an update reuses
    // a matching entry), so at most one bit of each vector is set.
    always_comb begin
        for (int i = 0; i < ENTRIES; i++) begin
            rd_match[i] = valid[i] && (tags[i] == pc_i[AWIDTH-1:2]);
            wr_match[i] = valid[i] && (tags[i] == update_pc_i[AWIDTH-1:2]);
        end
    end

    assign hit_o = (rd_match != '0);
    assign wr_hit = (wr_match != '0);

    // Select the matching entry: its target for fetch, its number for execute
    always_comb begin
        target_o = '0;
        wr_hit_idx = '0;
        for (int i = 0; i < ENTRIES; i++) begin
            target_o = rd_match[i] ? targets[i] : target_o;
            wr_hit_idx = wr_match[i] ? PTR_BITS'(i) : wr_hit_idx;
        end
    end

      // Next victim pointer; wraps at the last entry.
      function automatic logic [PTR_BITS-1:0] next_victim(input logic [PTR_BITS-1:0] current);
          next_victim = (current == PTR_BITS'(ENTRIES - 1)) ? '0 : current + 1'b1;
      endfunction

    // Update: reuse the entry of a PC already stored, else take the victim
    assign wr_idx = wr_hit ? wr_hit_idx : victim;

    // Valid bits and replacement pointer
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < ENTRIES; i++) valid[i] <= 1'b0;
            victim <= '0;
        end else if (update_i) begin
            valid[wr_idx] <= 1'b1;
            if (!wr_hit)
                  victim <= next_victim(victim);
        end
    end

    // Stored PCs and their targets
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < ENTRIES; i++) begin
                tags[i] <= '0;
                targets[i] <= '0;
            end
        end else if (update_i) begin
            tags[wr_idx] <= update_pc_i[AWIDTH-1:2];
            targets[wr_idx] <= update_target_i;
        end
    end

    // Simulation-only checks.
    `ifndef SYNTHESIS
    property p_wr_idx_in_range;
        @(posedge clk) disable iff (rst) int'(wr_idx) < ENTRIES;
    endproperty
    assert property (p_wr_idx_in_range) else $error("btb: write index out of range");
    `endif

endmodule : btb
