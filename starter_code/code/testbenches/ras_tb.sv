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

  localparam int AWIDTH = 32;
  localparam int DEPTH = 8;
  localparam int PTR_BITS = $clog2(DEPTH + 1);

  localparam logic [31:0] A = 32'h0100_0004;
  localparam logic [31:0] B = 32'h0100_0104;
  localparam logic [31:0] C = 32'h0100_0204;
  localparam logic [31:0] D = 32'h0100_0304;
  localparam logic [31:0] E = 32'h0100_0404;
  localparam logic [31:0] F = 32'h0100_0504;
  localparam logic [31:0] G = 32'h0100_0604;
  localparam logic [31:0] H = 32'h0100_0704;
  localparam logic [31:0] I = 32'h0100_0804;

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
    string               name;
    logic                push_en_i;
    logic [AWIDTH-1:0]   push_a_i;
    logic                pop_en_i;
    logic                rstr_en_i;
    logic [PTR_BITS-1:0] rstr_ptr_i;
    logic [AWIDTH-1:0]   exp_target_o;
    logic                exp_em_flag_o;
    logic [PTR_BITS-1:0] exp_ptr_o;
  } test_t;

  test_t tests [$];
  int number_of_tests;

  logic [AWIDTH-1:0] model_stack [DEPTH];
  int model_count = 0;

  // Add one row: expected outputs are the state before this operation.
  task automatic add_row(input string name, input logic push, input logic [AWIDTH-1:0] value,
                         input logic pop, input logic rstr, input logic [PTR_BITS-1:0] rptr);
    test_t t;
    t.name = name;
    t.push_en_i = push;
    t.push_a_i = value;
    t.pop_en_i = pop;
    t.rstr_en_i = rstr;
    t.rstr_ptr_i = rptr;
    t.exp_target_o = (model_count == 0) ? '0 : model_stack[model_count-1];
    t.exp_em_flag_o = (model_count == 0);
    t.exp_ptr_o = PTR_BITS'(model_count);
    tests.push_back(t);
    if (rstr)
      model_count = int'(rptr);
    else if (push && pop) begin
      if (model_count != 0) model_stack[model_count-1] = value;
    end else if (push) begin
      if (model_count < DEPTH) begin
        model_stack[model_count] = value;
        model_count = model_count + 1;
      end
    end else if (pop) begin
      if (model_count != 0) model_count = model_count - 1;
    end
  endtask


  initial begin
    // Stimulus is applied on the rising edge; the DUT commits on that same edge
    // from the prior cycle's inputs (NBA). Each row's expected outputs are the
    // state AFTER the previous row's operation has committed.

    // After reset: empty
    tests.push_back('{"idle after reset: empty",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // Single push A (commit visible next row)
    tests.push_back('{"push A",
                      1, A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"see A on top",
                      0, '0, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});

    // Push then pop back to empty
    tests.push_back('{"pop A",
                      0, '0, 1, 0, '0, A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"empty after pop",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // Nested push A,B,C then pop C,B,A
    tests.push_back('{"push A (nest)",
                      1, A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"push B (nest)",
                      1, B, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"push C (nest)",
                      1, C, 0, 0, '0, B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"top is C",
                      0, '0, 0, 0, '0, C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"pop C",
                      0, '0, 1, 0, '0, C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"top is B",
                      0, '0, 1, 0, '0, B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"top is A",
                      0, '0, 1, 0, '0, A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"empty after nest",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // Pop while empty: no-op
    tests.push_back('{"pop while empty",
                      0, '0, 1, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"still empty after pop",
                      0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});

    // Fill to DEPTH then one more push (shift oldest; top is newest)
    tests.push_back('{"fill 1 A", 1, A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"fill 2 B", 1, B, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"fill 3 C", 1, C, 0, 0, '0, B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"fill 4 D", 1, D, 0, 0, '0, C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"fill 5 E", 1, E, 0, 0, '0, D, 1'b0, PTR_BITS'(4)});
    tests.push_back('{"fill 6 F", 1, F, 0, 0, '0, E, 1'b0, PTR_BITS'(5)});
    tests.push_back('{"fill 7 G", 1, G, 0, 0, '0, F, 1'b0, PTR_BITS'(6)});
    tests.push_back('{"fill 8 H", 1, H, 0, 0, '0, G, 1'b0, PTR_BITS'(7)});
    tests.push_back('{"full top H", 0, '0, 0, 0, '0, H, 1'b0, PTR_BITS'(8)});
    // Overflow saturates: the push is dropped, so the stack is unchanged and the
    // top stays H. Shifting instead would overwrite the oldest entry, which a
    // pointer-only restore could not undo.
    tests.push_back('{"overflow push I", 1, I, 0, 0, '0, H, 1'b0, PTR_BITS'(8)});
    tests.push_back('{"full top stays H after overflow", 0, '0, 0, 0, '0, H, 1'b0, PTR_BITS'(8)});

    // Restore after speculative push: undo back to ptr=1 (only A)
    tests.push_back('{"reset via restore 0", 0, '0, 0, 1, PTR_BITS'(0), H, 1'b0, PTR_BITS'(8)});
    tests.push_back('{"empty after restore 0", 0, '0, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"push A before spec", 1, A, 0, 0, '0, '0, 1'b1, PTR_BITS'(0)});
    tests.push_back('{"spec push B", 1, B, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"spec push C", 1, C, 0, 0, '0, B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"see C before restore", 0, '0, 0, 0, '0, C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"restore to ptr=1", 0, '0, 0, 1, PTR_BITS'(1), C, 1'b0, PTR_BITS'(3)});
    tests.push_back('{"top A after restore", 0, '0, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});

    // Restore beats push/pop in the same cycle
    tests.push_back('{"push B again", 1, B, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});
    tests.push_back('{"see B", 0, '0, 0, 0, '0, B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"restore 1 over push C", 1, C, 0, 1, PTR_BITS'(1), B, 1'b0, PTR_BITS'(2)});
    tests.push_back('{"still A: restore won", 0, '0, 0, 0, '0, A, 1'b0, PTR_BITS'(1)});


      // Mixed sequence: fill, overflow, restore, refill, drain
      model_stack[0] = A;
      model_count = 1;
      add_row("seq push A", 1, A, 0, 0, '0);
      add_row("seq push B", 1, B, 0, 0, '0);
      add_row("seq push C", 1, C, 0, 0, '0);
      add_row("seq push D", 1, D, 0, 0, '0);
      add_row("seq push E", 1, E, 0, 0, '0);
      add_row("seq push F", 1, F, 0, 0, '0);
      add_row("seq push G", 1, G, 0, 0, '0);
      add_row("seq push H", 1, H, 0, 0, '0);
      add_row("seq push I overflow", 1, I, 0, 0, '0);
      add_row("seq pop", 0, '0, 1, 0, '0);
      add_row("seq pop", 0, '0, 1, 0, '0);
      add_row("seq pop", 0, '0, 1, 0, '0);
      add_row("seq restore 4", 0, '0, 0, 1, PTR_BITS'(4));
      add_row("seq push D again", 1, D, 0, 0, '0);
      add_row("seq push E again", 1, E, 0, 0, '0);
      add_row("seq push and pop", 1, F, 1, 0, '0);
      add_row("seq pop to 0", 0, '0, 1, 0, '0);
      add_row("seq pop to 0", 0, '0, 1, 0, '0);
      add_row("seq pop to 0", 0, '0, 1, 0, '0);
      add_row("seq pop to 0", 0, '0, 1, 0, '0);
      add_row("seq pop to 0", 0, '0, 1, 0, '0);
      add_row("seq restore 4 again", 0, '0, 0, 1, PTR_BITS'(4));
      add_row("seq push A after restore", 1, A, 0, 0, '0);
      add_row("seq final", 0, '0, 0, 0, '0);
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
      finish_test();
    end
  end

  test_t current;
  always @(negedge clk) begin
    if (!rst && test_counter > 0 && test_counter <= number_of_tests) begin
      current = tests[test_counter - 1];
      if (target_o === current.exp_target_o
          && em_flag_o === current.exp_em_flag_o
          && ptr_o === current.exp_ptr_o)
        passes++;
      else begin
        fails++;
        $display("  FAIL  %-28s target=%08h (exp %08h) empty=%0b (exp %0b) ptr=%0d (exp %0d)",
                 current.name, target_o, current.exp_target_o,
                 em_flag_o, current.exp_em_flag_o, ptr_o, current.exp_ptr_o);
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


  // Print result summary and finish.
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
