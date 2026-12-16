`include "constants.svh"

`include "ras.sv"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd200
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

module ras_tb;

  logic clk = 0;
  logic rst = 1;
  always #1 clk = ~clk;

  localparam int AWIDTH   = 32;
  localparam int DEPTH    = 8;
  localparam int PTR_BITS = $clog2(DEPTH + 1);

  // Distinct fake return PCs used as stack payloads.
  localparam logic [31:0] RET_A = 32'h0100_0004;
  localparam logic [31:0] RET_B = 32'h0100_0104;
  localparam logic [31:0] RET_C = 32'h0100_0204;
  localparam logic [31:0] RET_D = 32'h0100_0304;
  localparam logic [31:0] RET_E = 32'h0100_0404;
  localparam logic [31:0] RET_F = 32'h0100_0504;
  localparam logic [31:0] RET_G = 32'h0100_0604;
  localparam logic [31:0] RET_H = 32'h0100_0704;
  localparam logic [31:0] RET_I = 32'h0100_0804;

  logic                push_en;
  logic [AWIDTH-1:0]   push_addr;
  logic                pop_en;
  logic                restore_en;
  logic [PTR_BITS-1:0] restore_ptr;

  logic [AWIDTH-1:0]   predicted_target;
  logic                empty;
  logic [PTR_BITS-1:0] occupancy;

  ras #(
      .AWIDTH(AWIDTH),
      .DWIDTH(32),
      .DEPTH(DEPTH),
      .PTR_BITS(PTR_BITS)
  ) dut (
      .clk(clk),
      .rst(rst),
      .push_en_i(push_en),
      .push_addr_i(push_addr),
      .pop_en_i(pop_en),
      .restore_en_i(restore_en),
      .restore_ptr_i(restore_ptr),
      .predicted_target_o(predicted_target),
      .empty_o(empty),
      .occupancy_o(occupancy)
  );

  typedef struct {
    string               name;
    logic                push_en;
    logic [AWIDTH-1:0]   push_addr;
    logic                pop_en;
    logic                restore_en;
    logic [PTR_BITS-1:0] restore_ptr;
    logic [AWIDTH-1:0]   exp_predicted_target;
    logic                exp_empty;
    logic [PTR_BITS-1:0] exp_occupancy;
  } test_t;

  test_t tests [$];
  int number_of_tests;

  // Golden model used by add_row to compute expected outputs before the op.
  logic [AWIDTH-1:0] model_stack [DEPTH];
  int model_occupancy = 0;

  // Append one stimulus row. Expected outputs are the model state *before*
  // applying this operation (matches DUT visibility timing above).
  task automatic add_row(
      input string name,
      input logic do_push,
      input logic [AWIDTH-1:0] addr,
      input logic do_pop,
      input logic do_restore,
      input logic [PTR_BITS-1:0] restore_to
  );
    test_t t;
    t.name                  = name;
    t.push_en               = do_push;
    t.push_addr             = addr;
    t.pop_en                = do_pop;
    t.restore_en            = do_restore;
    t.restore_ptr           = restore_to;
    t.exp_predicted_target  = (model_occupancy == 0) ? '0 : model_stack[model_occupancy-1];
    t.exp_empty             = (model_occupancy == 0);
    t.exp_occupancy         = PTR_BITS'(model_occupancy);
    tests.push_back(t);

    if (do_restore)
      model_occupancy = int'(restore_to);
    else if (do_push && do_pop) begin
      if (model_occupancy != 0) model_stack[model_occupancy-1] = addr;
    end else if (do_push) begin
      if (model_occupancy < DEPTH) begin
        model_stack[model_occupancy] = addr;
        model_occupancy = model_occupancy + 1;
      end
    end else if (do_pop) begin
      if (model_occupancy != 0) model_occupancy = model_occupancy - 1;
    end
  endtask


  initial begin
    // ---------- After reset: empty ----------
    tests.push_back('{"idle after reset: empty",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // ---------- Single push then observe ----------
    tests.push_back('{"push RET_A",
                      1, RET_A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"see RET_A on top",
                      0, '0, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});

    // ---------- Push then pop back to empty ----------
    tests.push_back('{"pop RET_A",
                      0, '0, 1, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"empty after pop",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // ---------- Nested A,B,C then pop C,B,A ----------
    tests.push_back('{"push RET_A (nest)",
                      1, RET_A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"push RET_B (nest)",
                      1, RET_B, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"push RET_C (nest)",
                      1, RET_C, 0, 0, '0, RET_B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"top is RET_C",
                      0, '0, 0, 0, '0, RET_C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"pop RET_C",
                      0, '0, 1, 0, '0, RET_C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"top is RET_B",
                      0, '0, 1, 0, '0, RET_B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"top is RET_A",
                      0, '0, 1, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"empty after nest",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // ---------- Pop while empty: no-op ----------
    tests.push_back('{"pop while empty",
                      0, '0, 1, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"still empty after pop",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // ---------- Fill to DEPTH, then overflow (saturate) ----------
    tests.push_back('{"fill 1 RET_A", 1, RET_A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"fill 2 RET_B", 1, RET_B, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"fill 3 RET_C", 1, RET_C, 0, 0, '0, RET_B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"fill 4 RET_D", 1, RET_D, 0, 0, '0, RET_C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"fill 5 RET_E", 1, RET_E, 0, 0, '0, RET_D, 1'b0, PTR_BITS'(4)});
    tests.push_back('{"fill 6 RET_F", 1, RET_F, 0, 0, '0, RET_E, 1'b0, PTR_BITS'(5)});
    tests.push_back('{"fill 7 RET_G", 1, RET_G, 0, 0, '0, RET_F, 1'b0, PTR_BITS'(6)});
    tests.push_back('{"fill 8 RET_H", 1, RET_H, 0, 0, '0, RET_G, 1'b0, PTR_BITS'(7)});
    tests.push_back('{"full top RET_H", 0, '0, 0, 0, '0, RET_H, 1'b0, PTR_BITS'(8)});
    // Overflow saturates: the push is dropped so older entries stay valid for
    // a pointer-only restore. Shifting would overwrite the oldest entry.
    tests.push_back('{"overflow push RET_I", 1, RET_I, 0, 0, '0, RET_H, 1'b0, PTR_BITS'(8)});
    tests.push_back('{"full top stays RET_H after overflow", 0, '0, 0, 0, '0, RET_H, 1'b0, PTR_BITS'(8)});

    // ---------- Restore after speculative pushes ----------
    tests.push_back('{"reset via restore 0", 0, '0, 0, 1, PTR_BITS'(0), RET_H, 1'b0, PTR_BITS'(8)});
    tests.push_back('{"empty after restore 0", 0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"push RET_A before spec", 1, RET_A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"spec push RET_B", 1, RET_B, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"spec push RET_C", 1, RET_C, 0, 0, '0, RET_B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"see RET_C before restore", 0, '0, 0, 0, '0, RET_C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"restore to occupancy=1", 0, '0, 0, 1, PTR_BITS'(1), RET_C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"top RET_A after restore", 0, '0, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});

    // ---------- Restore beats push/pop in the same cycle ----------
    tests.push_back('{"push RET_B again", 1, RET_B, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"see RET_B", 0, '0, 0, 0, '0, RET_B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"restore 1 over push RET_C", 1, RET_C, 0, 1, PTR_BITS'(1), RET_B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"still RET_A: restore won", 0, '0, 0, 0, '0, RET_A, 1'b0, PTR_BITS'(1)});

    // ---------- Mixed sequence via golden-model helper ----------
    model_stack[0] = RET_A;
    model_occupancy = 1;
    add_row("seq push RET_A", 1, RET_A, 0, 0, '0);
    add_row("seq push RET_B", 1, RET_B, 0, 0, '0);
    add_row("seq push RET_C", 1, RET_C, 0, 0, '0);
    add_row("seq push RET_D", 1, RET_D, 0, 0, '0);
    add_row("seq push RET_E", 1, RET_E, 0, 0, '0);
    add_row("seq push RET_F", 1, RET_F, 0, 0, '0);
    add_row("seq push RET_G", 1, RET_G, 0, 0, '0);
    add_row("seq push RET_H", 1, RET_H, 0, 0, '0);
    add_row("seq push RET_I overflow", 1, RET_I, 0, 0, '0);
    add_row("seq pop", 0, '0, 1, 0, '0);
    add_row("seq pop", 0, '0, 1, 0, '0);
    add_row("seq pop", 0, '0, 1, 0, '0);
    add_row("seq restore 4", 0, '0, 0, 1, PTR_BITS'(4));
    add_row("seq push RET_D again", 1, RET_D, 0, 0, '0);
    add_row("seq push RET_E again", 1, RET_E, 0, 0, '0);
    add_row("seq push and pop", 1, RET_F, 1, 0, '0);
    add_row("seq pop to 0", 0, '0, 1, 0, '0);
    add_row("seq pop to 0", 0, '0, 1, 0, '0);
    add_row("seq pop to 0", 0, '0, 1, 0, '0);
    add_row("seq pop to 0", 0, '0, 1, 0, '0);
    add_row("seq pop to 0", 0, '0, 1, 0, '0);
    add_row("seq restore 4 again", 0, '0, 0, 1, PTR_BITS'(4));
    add_row("seq push RET_A after restore", 1, RET_A, 0, 0, '0);
    add_row("seq final", 0, '0, 0, 0, '0);

    number_of_tests = tests.size();
  end

  int test_counter = 0;
  int passes = 0;
  int fails = 0;

  always_ff @(posedge clk) begin
    if (rst) begin
      push_en     <= 0;
      push_addr   <= '0;
      pop_en      <= 0;
      restore_en  <= 0;
      restore_ptr <= '0;
      test_counter <= 0;
    end
    else if (test_counter < number_of_tests) begin
      push_en      <= tests[test_counter].push_en;
      push_addr    <= tests[test_counter].push_addr;
      pop_en       <= tests[test_counter].pop_en;
      restore_en   <= tests[test_counter].restore_en;
      restore_ptr  <= tests[test_counter].restore_ptr;
      test_counter <= test_counter + 1;
    end
    else begin
      finish_test();
    end
  end

  test_t current;
  always @(negedge clk) begin
    if (!rst && test_counter > 0 && test_counter <= number_of_tests) begin
      current = tests[test_counter - 1];
      if (predicted_target === current.exp_predicted_target
          && empty === current.exp_empty
          && occupancy === current.exp_occupancy)
        passes++;
      else begin
        fails++;
        $display("  FAIL  %-36s target=%08h (exp %08h) empty=%0b (exp %0b) occ=%0d (exp %0d)",
                 current.name, predicted_target, current.exp_predicted_target,
                 empty, current.exp_empty, occupancy, current.exp_occupancy);
      end
    end
  end

  integer cycle_counter = 0;
  always_ff @(posedge clk) begin
    cycle_counter <= cycle_counter + 1;
    if (cycle_counter < `RESET_CYCLES)
      rst <= 1;
    else
      rst <= 0;
    if (cycle_counter >= `TIMEOUT) begin
      $display("========== Simulation TIMEOUT!!! ==========");
      $finish;
    end
  end

  initial begin
    $dumpfile("ras_tb.vcd");
    $dumpvars(0, ras_tb);
  end

  task automatic finish_test();
    $display("=========================================");
    $display("Completed %0d Tests. Simulation Complete!", number_of_tests);
    if (fails == 0)
      $display("Test Passed  (%0d checks)", passes);
    else
      $display("Test Failed  (%0d of %0d checks failed)", fails, number_of_tests);
    $display("=========================================");
    $finish;
  endtask

endmodule : ras_tb
