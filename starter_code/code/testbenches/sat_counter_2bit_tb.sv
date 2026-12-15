`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd50
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

/*
 * sat_counter_2bit_tb: tests the next-state logic of the 2-bit saturating
 * counter. Every state (STRONG_NT, WEAK_NT, WEAK_T, STRONG_T) with both
 * outcomes, including saturation at both ends (00 stays 00 on not taken,
 * 11 stays 11 on taken).
 */
module sat_counter_2bit_tb;

    logic clk = 0;
    logic rst = 1;
    always #1 clk = ~clk;

    // Signals for this testbench
    logic [1:0] state;        // current counter value
    logic       taken;        // real branch outcome
    logic [1:0] next_state;   // counter value after the update

    sat_counter_2bit dut (
        .state_i(state),
        .taken_i(taken),
        .next_state_o(next_state)
    );

    typedef struct {
        string      name;
        logic [1:0] state;
        logic       taken;
        logic [1:0] exp_next;
    } test_t;

    test_t tests [$];        // list of all tests
    int number_of_tests;     // set once the list is built

    initial begin
        tests.push_back('{"STRONG_NT, not taken: stays",   2'b00, 1'b0, 2'b00});
        tests.push_back('{"STRONG_NT, taken -> WEAK_NT",   2'b00, 1'b1, 2'b01});
        tests.push_back('{"WEAK_NT, not taken -> STRONG_NT", 2'b01, 1'b0, 2'b00});
        tests.push_back('{"WEAK_NT, taken -> WEAK_T",      2'b01, 1'b1, 2'b10});
        tests.push_back('{"WEAK_T, not taken -> WEAK_NT",  2'b10, 1'b0, 2'b01});
        tests.push_back('{"WEAK_T, taken -> STRONG_T",     2'b10, 1'b1, 2'b11});
        tests.push_back('{"STRONG_T, not taken -> WEAK_T", 2'b11, 1'b0, 2'b10});
        tests.push_back('{"STRONG_T, taken: stays",        2'b11, 1'b1, 2'b11});
        number_of_tests = tests.size();
    end

    int test_counter = 0;
    int passes = 0;
    int fails = 0;

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= '0;
            taken <= '0;
            test_counter <= 0;
        end
        else if (test_counter < number_of_tests) begin
            state <= tests[test_counter].state;
            taken <= tests[test_counter].taken;
            test_counter <= test_counter + 1;
        end
        else begin
            finish_test();
        end
    end

    test_t current;   // the test being checked

    always @(negedge clk) begin
        if (!rst && test_counter > 0) begin
            current = tests[test_counter - 1];
            if (next_state === current.exp_next)
                passes++;
            else begin
                fails++;
                $display("  FAIL  %-34s next=%02b (expected %02b)",
                         current.name, next_state, current.exp_next);
            end
        end
    end

    /*
     * This block is to stop infinite loops, if you you see "SIMULATION TIMEOUT" it means either:
     *      1) The number of cycles before timeout is too few to capture the full length of your program.
     *      2) There is a flaw in your logic or execution causing an infinite loop. [THIS IS MOST LIKELY]
     */
    integer counter = 0;
    always_ff @(posedge clk) begin
        counter <= counter + 1;
        if (counter < `RESET_CYCLES) begin
            rst <= 1;
        end else begin
            rst <= 0;
        end
        if (counter >= `TIMEOUT) begin
            $display("========== Simulation TIMEOUT!!! ==========");
            $finish;
        end
    end

    // Dump commands to produce waveform files.
    initial begin
        $dumpfile("sat_counter_2bit_tb.vcd");
        $dumpvars(0, sat_counter_2bit_tb);
        $system("date");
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

endmodule : sat_counter_2bit_tb
