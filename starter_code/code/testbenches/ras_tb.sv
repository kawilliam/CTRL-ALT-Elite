`include "constants.svh"

`include "ras.sv"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd500
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

module ras_tb;

  logic clk = 0;
  logic rst = 1;
  always #1 clk = ~clk;

  localparam int AWIDTH = 32;
  localparam int DEPTH = 8;
  localparam int SPILL_PAGES = 3;
  localparam int MAX_DEPTH = DEPTH * (SPILL_PAGES + 1);
  localparam int PTR_BITS = $clog2(MAX_DEPTH + 1);
  localparam int CNT_BITS = $clog2(DEPTH + 1);
  localparam int PAGE_BITS = $clog2(SPILL_PAGES + 1);

  localparam logic [31:0] A = 32'h0100_0004;
  localparam logic [31:0] B = 32'h0100_0104;
  localparam logic [31:0] C = 32'h0100_0204;
  localparam logic [31:0] D = 32'h0100_0304;
  localparam logic [31:0] E = 32'h0100_0404;
  localparam logic [31:0] F = 32'h0100_0504;
  localparam logic [31:0] G = 32'h0100_0604;
  localparam logic [31:0] H = 32'h0100_0704;
  localparam logic [31:0] I = 32'h0100_0804;
  localparam logic [31:0] J = 32'h0100_0904;
  localparam logic [31:0] SWAP_ADDR = 32'h0100_9994;

  function automatic logic [31:0] addr_for(int n);
    return 32'h0100_0004 + ((n - 1) * 32'h0000_0100);
  endfunction

  function automatic logic [CNT_BITS-1:0] exp_cnt_for(int ptr);
    if (ptr >= SPILL_PAGES * DEPTH)
      return CNT_BITS'(ptr - SPILL_PAGES * DEPTH);
    else
      return CNT_BITS'(ptr % DEPTH);
  endfunction

  function automatic logic [PAGE_BITS-1:0] exp_spill_for(int ptr);
    if (ptr >= SPILL_PAGES * DEPTH)
      return PAGE_BITS'(SPILL_PAGES);
    else
      return PAGE_BITS'(ptr / DEPTH);
  endfunction

  logic push_en_i;
  logic [AWIDTH-1:0] push_a_i;
  logic pop_en_i;
  logic rstr_en_i;
  logic [PTR_BITS-1:0] rstr_ptr_i;
  logic [AWIDTH-1:0] target_o;
  logic em_flag_o;
  logic [PTR_BITS-1:0] ptr_o;

  ras #(
      .AWIDTH(AWIDTH),
      .DWIDTH(32),
      .DEPTH(DEPTH),
      .SPILL_PAGES(SPILL_PAGES),
      .MAX_DEPTH(MAX_DEPTH),
      .PTR_BITS(PTR_BITS)
  ) hut (
      .clk(clk),
      .rst(rst),
      .push_en_i(push_en_i),
      .push_a_i(push_a_i),
      .pop_en_i(pop_en_i),
      .rstr_en_i(rstr_en_i),
      .rstr_ptr_i(rstr_ptr_i),
      .target_o(target_o),
      .em_flag_o(em_flag_o),
      .ptr_o(ptr_o)
  );

  typedef struct {
    string                name;
    logic                 push_en_i;
    logic [AWIDTH-1:0]    push_a_i;
    logic                 pop_en_i;
    logic                 rstr_en_i;
    logic [PTR_BITS-1:0]  rstr_ptr_i;
    logic [AWIDTH-1:0]    exp_target_o;
    logic                 exp_em_flag_o;
    logic [PTR_BITS-1:0]  exp_ptr_o;
    logic [CNT_BITS-1:0]  exp_count;
    logic [PAGE_BITS-1:0] exp_spill;
  } test_t;

  test_t tests [$];
  int number_of_tests;

  function automatic void add_step(
      string name,
      logic push_en,
      logic [AWIDTH-1:0] push_a,
      logic pop_en,
      logic rstr_en,
      int rstr_ptr,
      logic [AWIDTH-1:0] exp_target,
      int exp_ptr
  );
    tests.push_back('{
      name,
      push_en,
      push_a,
      pop_en,
      rstr_en,
      PTR_BITS'(rstr_ptr),
      exp_target,
      (exp_ptr == 0) ? 1'b1 : 1'b0,
      PTR_BITS'(exp_ptr),
      exp_cnt_for(exp_ptr),
      exp_spill_for(exp_ptr)
    });
  endfunction

  initial begin
    // Stimulus is applied on the rising edge; the DUT commits on that same edge
    // from the prior cycle's inputs (NBA). Each row's expected outputs are the
    // state AFTER the previous row's operation has committed.

    // After reset: empty
    add_step("idle after reset: empty", 0, '0, 0, 0, 0, '0, 0);

    // Single push A (commit visible next row)
    add_step("push A", 1, A, 0, 0, 0, '0, 0);
    add_step("see A on top", 0, '0, 0, 0, 0, A, 1);

    // Pop back to empty
    add_step("pop A", 0, '0, 1, 0, 0, A, 1);
    add_step("empty after pop", 0, '0, 0, 0, 0, '0, 0);

    // Nested push A,B,C then pop C,B,A
    add_step("push A (nest)", 1, A, 0, 0, 0, '0, 0);
    add_step("push B (nest)", 1, B, 0, 0, 0, A, 1);
    add_step("push C (nest)", 1, C, 0, 0, 0, B, 2);
    add_step("top is C", 0, '0, 0, 0, 0, C, 3);
    add_step("pop C", 0, '0, 1, 0, 0, C, 3);
    add_step("pop B", 0, '0, 1, 0, 0, B, 2);
    add_step("pop A", 0, '0, 1, 0, 0, A, 1);
    add_step("empty after nest", 0, '0, 0, 0, 0, '0, 0);

    // Pop while empty: no-op
    add_step("pop while empty", 0, '0, 1, 0, 0, '0, 0);
    add_step("still empty after pop", 0, '0, 0, 0, 0, '0, 0);

    // Single-page spill on 8th push -> active stack becomes empty (count=0, spill=1)
    add_step("spill fill 1 A", 1, A, 0, 0, 0, '0, 0);
    add_step("spill fill 2 B", 1, B, 0, 0, 0, A, 1);
    add_step("spill fill 3 C", 1, C, 0, 0, 0, B, 2);
    add_step("spill fill 4 D", 1, D, 0, 0, 0, C, 3);
    add_step("spill fill 5 E", 1, E, 0, 0, 0, D, 4);
    add_step("spill fill 6 F", 1, F, 0, 0, 0, E, 5);
    add_step("spill fill 7 G", 1, G, 0, 0, 0, F, 6);
    add_step("spill fill 8 H (spills)", 1, H, 0, 0, 0, G, 7);
    // After 8th push: count=0, spill=1, target=H
    add_step("push 9 I into empty stack", 1, I, 0, 0, 0, H, 8);
    add_step("push 10 J", 1, J, 0, 0, 0, I, 9);
    add_step("pop 10 J", 0, '0, 1, 0, 0, J, 10);
    add_step("pop 9 I", 0, '0, 1, 0, 0, I, 9);
    // Active stack empty again (count=0, spill=1); popping H refills page 0
    add_step("pop 8 H (refills page 0)", 0, '0, 1, 0, 0, H, 8);
    add_step("pop 7 G", 0, '0, 1, 0, 0, G, 7);
    add_step("pop 6 F", 0, '0, 1, 0, 0, F, 6);
    add_step("pop 5 E", 0, '0, 1, 0, 0, E, 5);
    add_step("pop 4 D", 0, '0, 1, 0, 0, D, 4);
    add_step("pop 3 C", 0, '0, 1, 0, 0, C, 3);
    add_step("pop 2 B", 0, '0, 1, 0, 0, B, 2);
    add_step("pop 1 A", 0, '0, 1, 0, 0, A, 1);
    add_step("empty after single-page unwind", 0, '0, 0, 0, 0, '0, 0);

    // Multi-page spill: push all 32 entries (3 spilled pages + 8 active)
    for (int n = 1; n <= MAX_DEPTH; n++) begin
      add_step($sformatf("multi push %0d", n),
               1, addr_for(n), 0, 0, 0,
               (n == 1) ? '0 : addr_for(n - 1),
               n - 1);
    end
    // Saturated at MAX_DEPTH=32: 33rd push must be dropped
    add_step("saturate push 33 (dropped)", 1, addr_for(33), 0, 0, 0, addr_for(32), 32);
    add_step("top stays 32 after saturation", 0, '0, 0, 0, 0, addr_for(32), 32);

    // Unwind all 32 entries back to empty across all 3 spill pages
    for (int n = MAX_DEPTH; n >= 1; n--) begin
      add_step($sformatf("multi pop %0d", n),
               0, '0, 1, 0, 0,
               addr_for(n),
               n);
    end
    add_step("empty after 32-entry unwind", 0, '0, 0, 0, 0, '0, 0);

    // Same-page restore and restore-beats-push
    add_step("push A before spec", 1, A, 0, 0, 0, '0, 0);
    add_step("spec push B", 1, B, 0, 0, 0, A, 1);
    add_step("spec push C", 1, C, 0, 0, 0, B, 2);
    add_step("restore to ptr=1", 0, '0, 0, 1, 1, C, 3);
    add_step("push B again", 1, B, 0, 0, 0, A, 1);
    add_step("restore 1 over push C", 1, C, 0, 1, 1, B, 2);
    add_step("restore 0 to clear", 0, '0, 0, 1, 0, A, 1);
    add_step("empty after restore 0", 0, '0, 0, 0, 0, '0, 0);

    // Restore backward across 1 spill boundary (undo spill on 8th push + 9th push)
    for (int n = 1; n <= 9; n++) begin
      add_step($sformatf("rstr1 push %0d", n),
               1, addr_for(n), 0, 0, 0,
               (n == 1) ? '0 : addr_for(n - 1),
               n - 1);
    end
    add_step("rstr1 backward to ptr=7", 0, '0, 0, 1, 7, addr_for(9), 9);
    for (int n = 7; n >= 1; n--) begin
      add_step($sformatf("rstr1 verify pop %0d", n),
               0, '0, 1, 0, 0,
               addr_for(n),
               n);
    end
    add_step("rstr1 empty", 0, '0, 0, 0, 0, '0, 0);

    // Restore backward across 2 spill boundaries (ptr=18 -> ptr=5)
    for (int n = 1; n <= 18; n++) begin
      add_step($sformatf("rstr2 push %0d", n),
               1, addr_for(n), 0, 0, 0,
               (n == 1) ? '0 : addr_for(n - 1),
               n - 1);
    end
    add_step("rstr2 backward to ptr=5", 0, '0, 0, 1, 5, addr_for(18), 18);
    for (int n = 5; n >= 1; n--) begin
      add_step($sformatf("rstr2 verify pop %0d", n),
               0, '0, 1, 0, 0,
               addr_for(n),
               n);
    end
    add_step("rstr2 empty", 0, '0, 0, 0, 0, '0, 0);

    // Restore forward across refill boundary (undo speculative pop at count=0, spill=1)
    for (int n = 1; n <= 8; n++) begin
      add_step($sformatf("rstr_fwd push %0d", n),
               1, addr_for(n), 0, 0, 0,
               (n == 1) ? '0 : addr_for(n - 1),
               n - 1);
    end
    add_step("spec pop 8 (refills)", 0, '0, 1, 0, 0, addr_for(8), 8);
    add_step("restore forward to ptr=8", 0, '0, 0, 1, 8, addr_for(7), 7);
    // Also test speculative pop from count=1 (ptr=9 -> 8 -> restore 9)
    add_step("push 9 after fwd restore", 1, addr_for(9), 0, 0, 0, addr_for(8), 8);
    add_step("spec pop 9 (count 1->0)", 0, '0, 1, 0, 0, addr_for(9), 9);
    add_step("restore to ptr=9 keeps stack[0]", 0, '0, 0, 1, 9, addr_for(8), 8);
    add_step("pop 9 verified", 0, '0, 1, 0, 0, addr_for(9), 9);

    // Simultaneous push+pop when count=0 && spill_count=1 replaces spilled top
    add_step("swap top at count=0 spill=1", 1, SWAP_ADDR, 1, 0, 0, addr_for(8), 8);
    add_step("pop swapped top (refills)", 0, '0, 1, 0, 0, SWAP_ADDR, 8);
    for (int n = 7; n >= 1; n--) begin
      add_step($sformatf("final unwind pop %0d", n),
               0, '0, 1, 0, 0,
               addr_for(n),
               n);
    end
    add_step("final empty", 0, '0, 0, 0, 0, '0, 0);

    number_of_tests = tests.size();
  end

  int test_counter = 0;
  int passes = 0;
  int fails = 0;

  always_ff @(posedge clk) begin
    if (rst) begin
      push_en_i  <= 0;
      push_a_i   <= '0;
      pop_en_i   <= 0;
      rstr_en_i  <= 0;
      rstr_ptr_i <= '0;
      test_counter <= 0;
    end
    else if (test_counter < number_of_tests) begin
      push_en_i  <= tests[test_counter].push_en_i;
      push_a_i   <= tests[test_counter].push_a_i;
      pop_en_i   <= tests[test_counter].pop_en_i;
      rstr_en_i  <= tests[test_counter].rstr_en_i;
      rstr_ptr_i <= tests[test_counter].rstr_ptr_i;
      test_counter <= test_counter + 1;
    end
    else begin
      $display("=========================================");
      $display("Completed %0d Tests. Simulation Complete!", number_of_tests);
      if (fails == 0)
        $display("Test Passed  (%0d checks)", passes);
      else
        $display("Test Failed  (%0d of %0d checks failed)", fails, number_of_tests);
      $display("=========================================");
      $finish;
    end
  end

  test_t current;
  always @(negedge clk) begin
    if (!rst && test_counter > 0 && test_counter <= number_of_tests) begin
      current = tests[test_counter - 1];
      if (target_o === current.exp_target_o
          && em_flag_o === current.exp_em_flag_o
          && ptr_o === current.exp_ptr_o
          && hut.count === current.exp_count
          && hut.spill_count === current.exp_spill)
        passes++;
      else begin
        fails++;
        $display("  FAIL  %-32s target=%08h (exp %08h) empty=%0b (exp %0b) ptr=%0d (exp %0d) cnt=%0d (exp %0d) spill=%0d (exp %0d)",
                 current.name, target_o, current.exp_target_o,
                 em_flag_o, current.exp_em_flag_o,
                 ptr_o, current.exp_ptr_o,
                 hut.count, current.exp_count,
                 hut.spill_count, current.exp_spill);
      end
    end
  end

  integer counter = 0;
  always_ff @(posedge clk) begin
    counter <= counter + 1;
    if (counter < `RESET_CYCLES)
      rst <= 1;
    else
      rst <= 0;
    if (counter >= `TIMEOUT) begin
      $display("========== Simulation TIMEOUT!!! ==========");
      $finish;
    end
  end

  initial begin
    $dumpfile("ras_tb.vcd");
    $dumpvars(0, ras_tb);
  end

endmodule : ras_tb
