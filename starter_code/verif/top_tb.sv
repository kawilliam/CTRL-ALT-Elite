`include "constants.svh"

`timescale 1ns/1ps

`ifndef TIMEOUT
  `define TIMEOUT 32'd10000
`endif

`ifndef RESET_CYCLES
  `define RESET_CYCLES 2
`endif


module top_tb #(
   parameter int CORE_STAGE = 2,  // feature ladder, overridden with -GCORE_STAGE
   parameter bit FUSE_V2    = 1,  // 1 both fusion shapes, 0 v1 rule only
   parameter bit FORCE_LOAD_FWD = 0, // rubric baseline: all three bypass paths
   parameter bit NO_RAS     = 0   // measurement knob: rung 1 without the stack
);

   logic clk = 0;
   logic rst = 1;

   // Fusion observability: "found" is the recogniser firing, "used" is the
   // compile-time mask letting it act. Gated on pc_en so a stalled fetch does
   // not count the same pair twice.
   always_ff @(posedge clk) begin
      if (!rst) begin
      end
   end

   always #1 clk = ~clk;

   localparam int DWIDTH = 32;
   localparam int AWIDTH = 32;

   rv_core #(
      .AWIDTH(AWIDTH),
      .DWIDTH(DWIDTH),
      .CORE_STAGE(CORE_STAGE),
      .FUSE_V2(FUSE_V2),
      .FORCE_LOAD_FWD(FORCE_LOAD_FWD),
      .NO_RAS(NO_RAS)
   ) hut (
      .clk(clk),
      .reset(rst),
      .busy()
   );

   
   reg is_program = 0;
      
   logic [DWIDTH-1:0] first_test_register, second_test_register;
   string mem_path;

   assign first_test_register  = hut.register_file1.x[1];
   assign second_test_register = hut.register_file1.x[15];

   initial begin
      if (!$value$plusargs("MEM_PATH=%s", mem_path))
         mem_path = "";
   end

   function automatic bit path_has(string key);
      int n;
      int k;
      n = mem_path.len();
      k = key.len();
      if (k == 0 || n < k)
         return 1'b0;
      for (int i = 0; i <= n - k; i++) begin
         if (mem_path.substr(i, i + k - 1) == key)
            return 1'b1;
      end
      return 1'b0;
   endfunction

   function automatic bit x_is(int idx, logic [DWIDTH-1:0] expected);
      return hut.register_file1.x[idx] == expected;
   endfunction

   // Directed pipeline programs do not leave 1 in x1. Check the values they compute.
   function automatic bit pipeline_pass();
      if (path_has("5-stage-pipeline"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd30) && x_is(4, 32'd40) && x_is(5, 32'd50);
      if (path_has("br-taken"))
         return x_is(3, 32'd0) && x_is(4, 32'd0) && x_is(5, 32'd0) && x_is(6, 32'd0);
      if (path_has("load-use-stall") || path_has("wm-bypass-rs2-mem"))
         return x_is(2, 32'h010ffff8) && x_is(3, 32'd10) && x_is(4, 32'd10) && x_is(5, 32'd10);
      if (path_has("mx-bypass-rs1-alu"))
         return x_is(1, 32'd10) && x_is(2, 32'd30);
      if (path_has("mx-bypass-rs2-alu"))
         return x_is(1, 32'd10) && x_is(3, 32'd10);
      if (path_has("mx-bypass-rs1-brcomp"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd30) && x_is(4, 32'd40);
      if (path_has("mx-bypass-rs2-brcomp"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd30) && x_is(4, 32'd40);
      if (path_has("wd-stall"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd50);
      if (path_has("wx-bypass-rs1-alu"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd40);
      if (path_has("wx-bypass-rs2-alu"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd10);
      if (path_has("wx-bypass-rs1-brcomp") || path_has("wx-bypass-rs2-brcomp"))
         return x_is(1, 32'd10) && x_is(2, 32'd20) && x_is(3, 32'd30) && x_is(4, 32'd40);
      return first_test_register == 32'd1;
   endfunction

   // Latency counters to delay checks until instructions reach Writeback
   int ecall_delay_cnt    = 0;
   int program_delay_cnt  = 0;
   localparam int PIPELINE_CYCLES = 5; // Adjust based on your pipeline depth

   always_ff @(negedge clk) begin
      // --- ECALL TRIGGER & DELAY ---
      if (hut.f_insn == 32'h00000073) begin
         ecall_delay_cnt <= PIPELINE_CYCLES;
      end 
      else if (ecall_delay_cnt > 1) begin
         ecall_delay_cnt <= ecall_delay_cnt - 1;
      end 
      else if (ecall_delay_cnt == 1) begin
         ecall_delay_cnt <= 0;
         $display("========== Simulation Completed! ==========");
         if (pipeline_pass()) begin
            $display("Test Passed");
            print_metrics(); // Call the function to print metrics
         end else begin
            $display("Test Failed");
         end
         $display("========== Terminating Simulation due to ecall ==========");
         $finish;
      end

      // --- RET PROGRAM TRIGGER & DELAY ---
      if (hut.f_insn == 32'h00008067) is_program <= 1;

      if (is_program && (hut.register_file1.x[2] == 32'h01000000 + `MEM_DEPTH) && program_delay_cnt == 0) begin
         program_delay_cnt <= PIPELINE_CYCLES;
      end else if (program_delay_cnt > 1) begin
         program_delay_cnt <= program_delay_cnt - 1;
      end else if (program_delay_cnt == 1) begin
         program_delay_cnt <= 0;
         $display("========== Simulation Completed! ==========");
         if (second_test_register == 1) begin
            $display("Test Passed");
            print_metrics(); // Call the function to print metrics
         end else begin
            $display("Test Failed");
         end
         $display("========== Terminating Simulation due to program completion ==========");
         $finish;
      end
   end

   // Borrowed from clockgen.sv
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

   int total_cycles = 0;
   int insn_exe = 0;
   int stalls = 0;
   int squashes = 0;
   real cpi = 0.0;

   `ifdef HAS_STALL_SIGNAL
      `define GET_STALL (hut.stall)
   `else
      `define GET_STALL (0)
   `endif  
   `ifdef HAS_FLUSH_SIGNAL
      `define GET_FLUSH (hut.flush)
   `else
      `define GET_FLUSH (0)
   `endif

initial begin
      if (!$test$plusargs("nodump")) begin
        $dumpfile("top_tb.vcd");
        $dumpvars(0, top_tb);
      end
      $system("date");
      wait (!rst);
      forever begin
         @(posedge clk);

         total_cycles++;
         // +trace: one line per cycle, for the demo. Shows the phases where the
         // design extension acts: flush_d is a branch resolved in decode,
         // mispredict is an execute-stage redirect, stall is a load-use hold.
         if ($test$plusargs("trace")) begin
            $display("cyc %3d  pc=%08h  insn=%08h  flush=%b flush_d=%b mispred=%b stall=%b",
                     total_cycles, hut.pc, hut.f_insn, hut.flush, hut.flush_d,
                     hut.mispredict, hut.stall);
         end
         if (hut.flush) begin
            squashes++;
         end
         else if (hut.stall) begin
            stalls++;
         end
         if (hut.wb_wb1.pc_i != '0) begin
            insn_exe++;
         end
      end
   end

   function automatic void print_metrics();

      // Calculate CPI after cycle sync
      if ((total_cycles - stalls - squashes) > 0) begin
         cpi = real'(total_cycles) / real'(insn_exe);
      end else begin
         cpi = 0.0;
      end

      $display("\n===========================================");
      $display("       PIPELINE PERFORMANCE METRICS       ");
      $display("===========================================");
      $display("Total Cycles : %0d", total_cycles);
      $display("Stalls       : %0d", stalls);
      $display("Squashes     : %0d", squashes);
      $display("Final CPI    : %0.2f", cpi);
      $display("===========================================\n");
   endfunction

endmodule: top_tb

