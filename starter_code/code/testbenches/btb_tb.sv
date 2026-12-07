`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd50
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

/*
 * btb_tb: tests the direct-mapped BTB. The table is shrunk to 4 entries
 * (INDEX_BITS = 2) so two jumps can be made to share an entry.
 * Covers: cold after reset (all misses, including an unwritten entry whose
 * tag bits match), storing a target, separate
 * entries, update_i = 0 ignored, a read in the same cycle as a write sees
 * the old value, a changed target replacing the old one, a conflicting
 * jump evicting the entry, and the full tag telling apart PCs that differ
 * only in their top bits.
 *
 * Timing: each row is one clock cycle. The BTB is looked up for pc_i
 * (checked in that row) and may be written, but the write is only stored
 * at the end of the cycle. So each row's expected output is the table
 * BEFORE that row's own write.
 *
 * Targets are not reset, so target_o only means something on a hit:
 * it is checked only in rows that expect a hit.
 */
module btb_tb;

    logic clk = 0;
    logic rst = 1;
    always #1 clk = ~clk;

    localparam int AWIDTH = 32;
    localparam int INDEX_BITS = 2;   // 4 entries: index = PC[3:2], tag = PC[31:4]

    localparam logic [31:0] J1 = 32'h0100_0000;   // index 0
    localparam logic [31:0] J2 = 32'h0100_0004;   // index 1: a different entry
    localparam logic [31:0] J3 = 32'h0100_0010;   // index 0, different tag: same entry as J1
    localparam logic [31:0] J4 = 32'h1100_0010;   // index 0, differs from J3 only in PC[28]
    localparam logic [31:0] Z  = 32'h0000_0008;   // index 2 (never written), tag 0

    localparam logic [31:0] T1 = 32'h0100_0100;   // jump targets
    localparam logic [31:0] T2 = 32'h0100_0200;
    localparam logic [31:0] T3 = 32'h0100_0300;

    // Signals for this testbench
    logic [AWIDTH-1:0] pc;              // PC being fetched (looked up)
    logic              update;          // a jalr is in execute
    logic [AWIDTH-1:0] update_pc;       // its PC
    logic [AWIDTH-1:0] update_target;   // its real target
    logic              hit;             // pc has a stored target
    logic [AWIDTH-1:0] target;          // the stored target

    btb #(
        .AWIDTH(AWIDTH),
        .INDEX_BITS(INDEX_BITS)
    ) hut (
        .clk(clk),
        .rst(rst),
        .pc_i(pc),
        .update_i(update),
        .update_pc_i(update_pc),
        .update_target_i(update_target),
        .hit_o(hit),
        .target_o(target)
    );

    typedef struct {
        string             name;
        logic [AWIDTH-1:0] pc;
        logic              update;
        logic [AWIDTH-1:0] update_pc;
        logic [AWIDTH-1:0] update_target;
        logic              exp_hit;
        logic [AWIDTH-1:0] exp_target;
    } test_t;

    test_t tests [$];        // list of all tests
    int number_of_tests;     // set once the list is built

    initial begin
        //                 name                                     pc   update upd_pc upd_target  hit  target
        // Cold after reset
        tests.push_back('{"cold after reset: miss",                 J1,  0,     '0,    '0,         0,   '0});
        // An entry never written must miss whatever its tag bits hold (valid bit)
        tests.push_back('{"unwritten entry, tag 0: miss",           Z,   0,     '0,    '0,         0,   '0});

        // Store J1 -> T1. Same cycle: the lookup sees the old (empty) entry
        tests.push_back('{"write J1->T1: lookup is old value",      J1,  1,     J1,    T1,         0,   '0});
        tests.push_back('{"next cycle: J1 hits T1",                 J1,  0,     '0,    '0,         1,   T1});

        // A different entry
        tests.push_back('{"J2 cold (other entry)",                  J2,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"write J2->T2",                           J2,  1,     J2,    T2,         0,   '0});
        tests.push_back('{"J2 hits T2",                             J2,  0,     '0,    '0,         1,   T2});
        tests.push_back('{"J1 unaffected",                          J1,  0,     '0,    '0,         1,   T1});

        // update_i = 0: the other update fields must be ignored
        tests.push_back('{"update_i=0 ignored (J1->T3)",            J1,  0,     J1,    T3,         1,   T1});
        tests.push_back('{"J1 still T1",                            J1,  0,     '0,    '0,         1,   T1});

        // The target changes (e.g. a function pointer now points elsewhere)
        tests.push_back('{"write J1->T3: lookup is old T1",         J1,  1,     J1,    T3,         1,   T1});
        tests.push_back('{"J1 now hits T3",                         J1,  0,     '0,    '0,         1,   T3});

        // Conflict: J3 shares J1's entry with a different tag
        tests.push_back('{"J3 misses: tag differs from J1",         J3,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"write J3->T2 (takes the entry)",         J3,  1,     J3,    T2,         0,   '0});
        tests.push_back('{"J3 hits T2",                             J3,  0,     '0,    '0,         1,   T2});
        tests.push_back('{"J1 evicted",                             J1,  0,     '0,    '0,         0,   '0});

        // Full tag: J4 differs from J3 only in a top bit
        tests.push_back('{"J4 misses: full tag differs from J3",    J4,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"J2 unaffected",                          J2,  0,     '0,    '0,         1,   T2});

        number_of_tests = tests.size();
    end

    int test_counter = 0;
    int passes = 0;
    int fails = 0;

    always_ff @(posedge clk) begin
        if (rst) begin
            pc            <= '0;
            update        <= 0;
            update_pc     <= '0;
            update_target <= '0;
            test_counter  <= 0;
        end
        else if (test_counter < number_of_tests) begin
            pc            <= tests[test_counter].pc;
            update        <= tests[test_counter].update;
            update_pc     <= tests[test_counter].update_pc;
            update_target <= tests[test_counter].update_target;
            test_counter  <= test_counter + 1;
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
            // target_o is only checked when a hit is expected
            if (hit === current.exp_hit && (!current.exp_hit || target === current.exp_target))
                passes++;
            else begin
                fails++;
                $display("  FAIL  %-40s hit=%0b (expected %0b)  target=%08h (expected %08h)",
                         current.name, hit, current.exp_hit, target, current.exp_target);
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
        $dumpfile("btb_tb.vcd");
        $dumpvars(0, btb_tb);
        $system("date");
    end

endmodule : btb_tb
