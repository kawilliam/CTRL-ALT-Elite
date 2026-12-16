`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd50
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif

/*
 * btb_tb: tests the fully associative BTB with 2 entries (the size used in
 * rv_core).
 * Covers: cold after reset (all misses, including a PC whose tag bits are
 * all 0), storing a target, two PCs stored at the same time with the same
 * low bits (any PC can go in any entry), update_i = 0 ignored, a read in
 * the same cycle as a write sees the old value, a changed target
 * rewriting its own entry (without moving the replacement pointer), FIFO
 * replacement once the table is full (oldest entry first, then the other,
 * then back to the first), and the full tag telling apart PCs that differ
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
    localparam int ENTRIES = 2;

    // Jump PCs. Their low bits are all the same, so only the full tag tells
    // them apart; any of them can go in either entry.
    localparam logic [31:0] J1 = 32'h0100_0000;
    localparam logic [31:0] J2 = 32'h0100_0010;
    localparam logic [31:0] J3 = 32'h0100_0020;
    localparam logic [31:0] J4 = 32'h0100_0030;
    localparam logic [31:0] J5 = 32'h1100_0020;   // differs from J3 only in PC[28]
    localparam logic [31:0] Z  = 32'h0000_0000;   // tag 0, never written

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
        .ENTRIES(ENTRIES)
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
        // Unwritten entries must miss even for a PC whose tag is all 0 (valid bits)
        tests.push_back('{"PC with tag 0: miss",                    Z,   0,     '0,    '0,         0,   '0});

        // Store J1 -> T1 (entry 0). Same cycle: the lookup sees the old (empty) table
        tests.push_back('{"write J1->T1: lookup is old value",      J1,  1,     J1,    T1,         0,   '0});
        tests.push_back('{"next cycle: J1 hits T1",                 J1,  0,     '0,    '0,         1,   T1});

        // Store J2 -> T2 (entry 1); J1 and J2 are both kept.
        // The table is now full and the pointer wraps back to entry 0.
        tests.push_back('{"write J2->T2",                           J2,  1,     J2,    T2,         0,   '0});
        tests.push_back('{"J2 hits T2",                             J2,  0,     '0,    '0,         1,   T2});
        tests.push_back('{"J1 kept alongside J2",                   J1,  0,     '0,    '0,         1,   T1});

        // update_i = 0: the other update fields must be ignored
        tests.push_back('{"update_i=0 ignored (J1->T3)",            J1,  0,     J1,    T3,         1,   T1});
        tests.push_back('{"J1 still T1",                            J1,  0,     '0,    '0,         1,   T1});

        // The target changes: J2 rewrites its own entry (1), not the entry the
        // pointer names (0), and the pointer stays at entry 0
        tests.push_back('{"write J2->T3: lookup is old T2",         J2,  1,     J2,    T3,         1,   T2});
        tests.push_back('{"J2 now hits T3",                         J2,  0,     '0,    '0,         1,   T3});
        tests.push_back('{"J1 still T1",                            J1,  0,     '0,    '0,         1,   T1});

        // Table full: J3 replaces the oldest entry (0, J1), not J2
        tests.push_back('{"write J3->T1 (replaces J1)",             J3,  1,     J3,    T1,         0,   '0});
        tests.push_back('{"J3 hits T1",                             J3,  0,     '0,    '0,         1,   T1});
        tests.push_back('{"J1 evicted",                             J1,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"J2 kept",                                J2,  0,     '0,    '0,         1,   T3});

        // J4 replaces the next oldest entry (1, J2)
        tests.push_back('{"write J4->T2 (replaces J2)",             J4,  1,     J4,    T2,         0,   '0});
        tests.push_back('{"J4 hits T2",                             J4,  0,     '0,    '0,         1,   T2});
        tests.push_back('{"J2 evicted",                             J2,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"J3 kept",                                J3,  0,     '0,    '0,         1,   T1});

        // Full tag: J5 differs from J3 only in a top bit, so it misses. It is
        // then stored over entry 0 (J3) again: the pointer wrapped back
        tests.push_back('{"J5 misses: full tag differs from J3",    J5,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"write J5->T3 (replaces J3)",             J5,  1,     J5,    T3,         0,   '0});
        tests.push_back('{"J5 hits T3",                             J5,  0,     '0,    '0,         1,   T3});
        tests.push_back('{"J3 evicted",                             J3,  0,     '0,    '0,         0,   '0});
        tests.push_back('{"J4 kept",                                J4,  0,     '0,    '0,         1,   T2});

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
            finish_test();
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

endmodule : btb_tb
