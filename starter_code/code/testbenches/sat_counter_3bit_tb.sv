`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd50
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

/*
 * sat_counter_3bit_tb: tests the next-state logic of the 3-bit saturating
 * counter. Every state (NT3 = 000 ... T3 = 111) with both outcomes: taken
 * moves up one state, not taken moves down one. Covers saturation at both
 * ends (000 on not taken, 111 on taken) and the 011 <-> 100 crossing
 * between the not-taken and taken halves.
 */
module sat_counter_3bit_tb;

    logic clk = 0;
    logic rst = 1;
    always #1 clk = ~clk;

    // Signals for this testbench
    logic [2:0] state;        // current counter value
    logic       taken;        // real branch outcome
    logic [2:0] next_state;   // counter value after the update

    sat_counter_3bit hut (
        .state_i(state),
        .taken_i(taken),
        .next_state_o(next_state)
    );

    typedef struct {
        string      name;
        logic [2:0] state;
        logic       taken;
        logic [2:0] exp_next;
    } test_t;

    test_t tests [$];        // list of all tests
    int number_of_tests;     // set once the list is built

    initial begin
        tests.push_back('{"NT3, not taken: stays",         3'b000, 1'b0, 3'b000});
        tests.push_back('{"NT3, taken -> NT2",             3'b000, 1'b1, 3'b001});
        tests.push_back('{"NT2, not taken -> NT3",         3'b001, 1'b0, 3'b000});
        tests.push_back('{"NT2, taken -> NT1",             3'b001, 1'b1, 3'b010});
        tests.push_back('{"NT1, not taken -> NT2",         3'b010, 1'b0, 3'b001});
        tests.push_back('{"NT1, taken -> NT0",             3'b010, 1'b1, 3'b011});
        tests.push_back('{"NT0, not taken -> NT1",         3'b011, 1'b0, 3'b010});
        tests.push_back('{"NT0, taken -> T0 (crosses)",    3'b011, 1'b1, 3'b100});
        tests.push_back('{"T0, not taken -> NT0 (crosses)", 3'b100, 1'b0, 3'b011});
        tests.push_back('{"T0, taken -> T1",               3'b100, 1'b1, 3'b101});
        tests.push_back('{"T1, not taken -> T0",           3'b101, 1'b0, 3'b100});
        tests.push_back('{"T1, taken -> T2",               3'b101, 1'b1, 3'b110});
        tests.push_back('{"T2, not taken -> T1",           3'b110, 1'b0, 3'b101});
        tests.push_back('{"T2, taken -> T3",               3'b110, 1'b1, 3'b111});
        tests.push_back('{"T3, not taken -> T2",           3'b111, 1'b0, 3'b110});
        tests.push_back('{"T3, taken: stays",              3'b111, 1'b1, 3'b111});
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

    test_t current;   // the test being checked

    always @(negedge clk) begin
        if (!rst && test_counter > 0) begin
            current = tests[test_counter - 1];
            if (next_state === current.exp_next)
                passes++;
            else begin
                fails++;
                $display("  FAIL  %-34s next=%03b (expected %03b)",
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
        $dumpfile("sat_counter_3bit_tb.vcd");
        $dumpvars(0, sat_counter_3bit_tb);
        $system("date");
    end

endmodule : sat_counter_3bit_tb
