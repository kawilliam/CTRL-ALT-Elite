`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd60
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

/*
 * bht_2way_tb: tests the 2-way set-associative BHT with LRU replacement.
 * Two copies get the same inputs: hut2 with 2-bit counters and hut3 with
 * 3-bit counters. The table is shrunk to 4 counters (INDEX_BITS = 2), i.e.
 * 2 sets x 2 ways, and branches A, B, C all map to set 0, so three branches
 * compete for two ways.
 * Covers: cold after reset, the counter module in use, two branches in one
 * set coexisting, the least recently used way being evicted (in both
 * directions), training a branch already present not allocating a new way,
 * a new branch starting cold, update_i = 0 ignored, and a read in the same
 * cycle as a write seeing the old value.
 *
 * Timing: each row is one clock cycle. The BHT predicts for pc_i (checked
 * in that row) and may train a counter, but the trained value is only
 * stored at the end of the cycle. So each row's expected prediction is the
 * table BEFORE that row's own training.
 */
module bht_2way_tb;

    logic clk = 0;
    logic rst = 1;
    always #1 clk = ~clk;

    localparam int AWIDTH = 32;
    localparam int INDEX_BITS = 2;   // 4 counters = 2 sets x 2 ways: set = PC[2], tag = PC[10:3]

    localparam logic [31:0] A = 32'h0100_0000;   // set 0, tag 0x00
    localparam logic [31:0] B = 32'h0100_0008;   // set 0, tag 0x01
    localparam logic [31:0] C = 32'h0100_0010;   // set 0, tag 0x02

    // Signals for this testbench
    logic [AWIDTH-1:0] pc;             // PC being fetched (predicted)
    logic              update;         // a branch is in execute
    logic [AWIDTH-1:0] update_pc;      // its PC
    logic              update_taken;   // its real outcome
    logic              taken_2bit;     // prediction of the 2-bit BHT
    logic              taken_3bit;     // prediction of the 3-bit BHT

    bht_2way #(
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

    bht_2way #(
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
        // Set 0 contents after each row are noted as [way 0 | way 1 | lru = way replaced next]
        //                 name                                      pc  update upd_pc taken  2bit  3bit
        // Cold after reset                                                                         [- | - | 0]
        tests.push_back('{"cold after reset",                        A,  0,     '0,    0,     0,    0});

        // A fills way 0                                                                            [A | - | 1]
        tests.push_back('{"train A taken #1 (fills way 0)",          A,  1,     A,     1,     0,    0});
        tests.push_back('{"train A taken #2",                        A,  1,     A,     1,     0,    0});
        tests.push_back('{"read A: 3-bit still not taken",           A,  0,     '0,    0,     1,    0});

        // B fills way 1, A stays                                                                   [A | B | 0]
        tests.push_back('{"train B taken #1 (fills way 1)",          B,  1,     B,     1,     0,    0});
        tests.push_back('{"train B taken #2",                        B,  1,     B,     1,     0,    0});
        tests.push_back('{"A and B coexist in set 0",                A,  0,     '0,    0,     1,    0});
        tests.push_back('{"read B",                                  B,  0,     '0,    0,     1,    0});

        // Use A, then C evicts B (least recently used)                                             [A | B | 1]
        tests.push_back('{"train A: A most recently used",           A,  1,     A,     1,     1,    0});
        //                                                                                          [A | C | 0]
        tests.push_back('{"C taken: evicts B (LRU)",                 C,  1,     C,     1,     0,    0});
        tests.push_back('{"A kept",                                  A,  0,     '0,    0,     1,    0});
        tests.push_back('{"B evicted",                               B,  0,     '0,    0,     0,    0});
        tests.push_back('{"C starts cold, not B's counter",          C,  0,     '0,    0,     0,    0});

        // update_i = 0: the other update fields must be ignored
        tests.push_back('{"update_i=0 ignored (A taken)",            A,  0,     A,     1,     1,    0});
        tests.push_back('{"A unchanged",                             A,  0,     '0,    0,     1,    0});

        // Same cycle: the read sees the old value, the write lands at the clock edge
        tests.push_back('{"train C taken: read is old value",        C,  1,     C,     1,     0,    0});
        tests.push_back('{"next cycle: C taken",                     C,  0,     '0,    0,     1,    0});

        // B returns and evicts A, now the least recently used                                      [B | C | 1]
        tests.push_back('{"B taken: evicts A (LRU)",                 B,  1,     B,     1,     0,    0});
        tests.push_back('{"A evicted",                               A,  0,     '0,    0,     0,    0});
        tests.push_back('{"C kept",                                  C,  0,     '0,    0,     1,    0});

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
        $dumpfile("bht_2way_tb.vcd");
        $dumpvars(0, bht_2way_tb);
        $system("date");
    end

endmodule : bht_2way_tb
