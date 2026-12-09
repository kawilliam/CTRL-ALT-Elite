`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd50
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

/*
 * bht_tb: tests the direct-mapped BHT. Two copies get the same inputs:
 * hut2 with 2-bit counters and hut3 with 3-bit counters, so one run checks
 * both counter options. The table is shrunk to 4 entries (INDEX_BITS = 2)
 * so two branches can be made to share an entry.
 * Covers: cold after reset, learning taken (2-bit flips after 2, 3-bit
 * after 4), separate entries, update_i = 0 ignored, a read in the same
 * cycle as a write sees the old value, hysteresis, the tag check, and a
 * new branch taking over an entry starting cold.
 *
 * Timing: each row is one clock cycle. The BHT predicts for pc_i (checked
 * in that row) and may train a counter, but the trained value is only
 * stored at the end of the cycle. So each row's expected prediction is the
 * table BEFORE that row's own training.
 */
module bht_tb;

    logic clk = 0;
    logic rst = 1;
    always #1 clk = ~clk;

    localparam int AWIDTH = 32;
    localparam int INDEX_BITS = 2;   // 4 entries: index = PC[3:2], tag = PC[11:4]

    localparam logic [31:0] A = 32'h0100_0000;   // index 0, tag 0x00
    localparam logic [31:0] B = 32'h0100_0010;   // index 0, tag 0x01: same entry as A
    localparam logic [31:0] C = 32'h0100_0004;   // index 1, tag 0x00: a different entry

    // Signals for this testbench
    logic [AWIDTH-1:0] pc;             // PC being fetched (predicted)
    logic              update;         // a branch is in execute
    logic [AWIDTH-1:0] update_pc;      // its PC
    logic              update_taken;   // its real outcome
    logic              taken_2bit;     // prediction of the 2-bit BHT
    logic              taken_3bit;     // prediction of the 3-bit BHT

    bht #(
        .AWIDTH(AWIDTH),
        .INDEX_BITS(INDEX_BITS),
        .CTR_BITS(2)
    ) hut2 (
        .clk(clk),
        .rst(rst),
        .pc_i(pc),
        .update_i(update),
        .update_pc_i(update_pc),
        .update_taken_i(update_taken),
        .taken_o(taken_2bit)
    );

    bht #(
        .AWIDTH(AWIDTH),
        .INDEX_BITS(INDEX_BITS),
        .CTR_BITS(3)
    ) hut3 (
        .clk(clk),
        .rst(rst),
        .pc_i(pc),
        .update_i(update),
        .update_pc_i(update_pc),
        .update_taken_i(update_taken),
        .taken_o(taken_3bit)
    );

    typedef struct {
        string             name;
        logic [AWIDTH-1:0] pc;
        logic              update;
        logic [AWIDTH-1:0] update_pc;
        logic              update_taken;
        logic              exp_taken_2bit;
        logic              exp_taken_3bit;
    } test_t;

    test_t tests [$];        // list of all tests
    int number_of_tests;     // set once the list is built

    initial begin
        //                 name                                      pc  update upd_pc taken  2bit  3bit
        // Cold after reset
        tests.push_back('{"cold after reset",                        A,  0,     '0,    0,     0,    0});

        // Learn taken: A counter goes 00/000 -> 01/001 -> 10/010 -> 11/011 -> 11/100
        tests.push_back('{"train A taken #1",                        A,  1,     A,     1,     0,    0});
        tests.push_back('{"train A taken #2",                        A,  1,     A,     1,     0,    0});
        tests.push_back('{"train A taken #3: 2-bit flips",           A,  1,     A,     1,     1,    0});
        tests.push_back('{"train A taken #4",                        A,  1,     A,     1,     1,    0});
        tests.push_back('{"read A: 3-bit flips after 4",             A,  0,     '0,    0,     1,    1});

        // A different entry is not affected
        tests.push_back('{"C cold (other entry) while A taken",      C,  0,     '0,    0,     0,    0});

        // update_i = 0: the other update fields must be ignored
        tests.push_back('{"update_i=0 ignored (A not taken)",        A,  0,     A,     0,     1,    1});

        // Same cycle: the read sees the old value, the write lands at the clock edge
        // A counter goes 11/100 -> 10/011
        tests.push_back('{"train A not taken: read is old value",    A,  1,     A,     0,     1,    1});
        tests.push_back('{"next cycle: 2-bit holds, 3-bit drops",    A,  0,     '0,    0,     1,    0});

        // Tag: B shares A's entry but has a different tag
        tests.push_back('{"B misses: tag differs from A",            B,  0,     '0,    0,     0,    0});
        tests.push_back('{"B takes the entry over",                  B,  1,     B,     1,     0,    0});
        tests.push_back('{"B starts cold, not A's counter",          B,  0,     '0,    0,     0,    0});
        tests.push_back('{"A evicted",                               A,  0,     '0,    0,     0,    0});

        number_of_tests = tests.size();
    end

    int test_counter = 0;
    int passes = 0;
    int fails = 0;

    always_ff @(posedge clk) begin
        if (rst) begin
            pc           <= '0;
            update       <= 0;
            update_pc    <= '0;
            update_taken <= 0;
            test_counter <= 0;
        end
        else if (test_counter < number_of_tests) begin
            pc           <= tests[test_counter].pc;
            update       <= tests[test_counter].update;
            update_pc    <= tests[test_counter].update_pc;
            update_taken <= tests[test_counter].update_taken;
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
        if (!rst && test_counter > 0 && test_counter <= number_of_tests) begin
            current = tests[test_counter - 1];
            if (taken_2bit === current.exp_taken_2bit && taken_3bit === current.exp_taken_3bit)
                passes++;
            else begin
                fails++;
                $display("  FAIL  %-40s 2-bit=%0b (expected %0b)  3-bit=%0b (expected %0b)",
                         current.name, taken_2bit, current.exp_taken_2bit,
                         taken_3bit, current.exp_taken_3bit);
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
        $dumpfile("bht_tb.vcd");
        $dumpvars(0, bht_tb);
        $system("date");
    end

endmodule : bht_tb
