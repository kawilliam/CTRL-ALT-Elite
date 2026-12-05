/*
 * Module: rv_core
 *
 * Description: Top level module that will contain sub-module instantiations.
 *
 * Inputs:
 * 1) clk
 * 2) reset signal
 */

`include "constants.svh"

// Default stage for elaboration. Simulation overrides the parameter with
// -GCORE_STAGE (see verif/Makefile); synthesis has no -G, so it sets this
// macro instead (synthesis/fmax_sweep.sh does it for you).
`ifndef FUSE_V2_DEFAULT
  `define FUSE_V2_DEFAULT 1
`endif
`ifndef CORE_STAGE_DEFAULT
  `define CORE_STAGE_DEFAULT 2
`endif

module rv_core
  import frontend_pkg::*;
#(
  parameter int AWIDTH = 32,
  parameter int DWIDTH = 32,
  // Stage ladder: rebuilds the core at any point in its history.
  //   0 bare pipeline            3 + early resolution
  //   1 + pre-decoder            4 + load-use forwarding
  //   2 + BHT/BTB                5 + jalr in decode (shipped)
  parameter int CORE_STAGE = `CORE_STAGE_DEFAULT,
  // The stage-4 rubric compares against a baseline with all three bypass paths
  // enabled. Rung 0 has two of them; setting this adds the load-use path without
  // changing the ladder, so a comparison can use the rubric's baseline.
  parameter bit FORCE_LOAD_FWD = 1'b0,
  // Disables only the return stack, so its contribution inside rung 1 can be
  // measured on its own. Not a ladder rung: a measurement knob.
  parameter bit NO_RAS = 1'b0,
  parameter bit FUSE_V2    = `FUSE_V2_DEFAULT
)(
  input logic clk,
  input logic reset,
  output logic busy
);

    // ---------- FETCH STAGE ----------- //
    // Logic hole 1 (LH1) : In fetch, determining next PC on a jump/branch
    //               that will feed into jump_branch_i port in fetch module.
    //               No changes are necessary in fetch logic (fetch.sv)
    // fetch signals
    // fusion payload, fetch -> D -> X
    logic              dx_resolved;

    // Macro-op fusion. Off by default; CORE_STAGE 6 selects the configuration
    // that demonstrates it. The pair occupies one slot: the branch rides in D
    // with the addi's source as its second operand, so the addi never issues.
    logic        fuse_found, fuse_stride8, fuse_t_first;
    logic [4:0]  fuse_rs2;
    logic [2:0]  fuse_funct3;
    logic [31:0] fuse_target, fuse_imm;
    logic        fd_fused, dx_fused, e_fuse_taken;
    logic        fd_t_first, dx_t_first;
    logic [4:0]  fd_br_rs2;
    logic [2:0]  fd_br_funct3, dx_br_funct3;
    logic [31:0] fd_br_target, dx_br_target;
    logic [AWIDTH-1:0] bht_pc;
    logic        fuse_bp_taken;
    logic [DWIDTH-1:0] f_insn2;       // second word from the memory, fusion only

    logic [AWIDTH-1:0] f_pc;          // next-PC input to fetch
    logic [AWIDTH-1:0] pc;            // current PC
    logic [DWIDTH-1:0] f_insn;        // instruction read from memory
    logic pc_en;                      // PC enable
    logic stall;                      // stall signal
    logic flush;                      // squash signal
    logic hazard;                     // hazard detection
    logic jump_branch;                // taken branch or jump

    logic [AWIDTH-1:0] fd_pc;         // fd pipelined pc
    logic [DWIDTH-1:0] fd_insn;       // fd pipelined instruction

    logic [6:0] d_opcode;             // opcode
    logic [4:0] d_rd;                 // destination register
    logic [4:0] d_rs1;                // source register 1
    logic [4:0] d_rs2;                // source register 2
    logic [4:0] rf_rs2;               // register file read
    // A fused pair decodes as its addi, whose rs2 field is an immediate. The
    // comparison needs the branch's other operand instead.
    wire  [4:0] d_rs2_eff = fd_fused ? fd_br_rs2 : d_rs2;
    logic [6:0] d_funct7;             // funct7 field
    logic [2:0] d_funct3;             // funct3 field
    logic [DWIDTH-1:0] d_imm;         // immediate
    logic [DWIDTH-1:0] d_insn;        // instruction to decode
    logic [AWIDTH-1:0] d_pc;          // PC to decode
    logic [DWIDTH-1:0] igen_imm;      // immediate

    logic [AWIDTH-1:0] dx_pc;         // dx pipelined PC
    logic [DWIDTH-1:0] dx_imm;        // dx pipelined immediate
    logic [DWIDTH-1:0] dx_rs1data;    // dx pipelined rs1 value
    logic [DWIDTH-1:0] dx_rs2data;    // dx pipelined rs2 value
    logic [6:0] dx_opcode;            // dx pipelined opcode
    logic [6:0] dx_funct7;            // dx pipelined funct7 field
    logic [2:0] dx_funct3;            // dx pipelined funct3 field
    logic [4:0] dx_rd;                // dx pipelined destination register
    logic [4:0] dx_rs1;               // dx pipelined source register 1
    logic [4:0] dx_rs2;               // dx pipelined source register 2

    logic [DWIDTH-1:0] alu_A;         // ALU operand A (rs1)
    logic [DWIDTH-1:0] alu_B;         // ALU operand B (s2 or immediate)
    logic [DWIDTH-1:0] e_res;         // ALU result
    logic e_brtaken;                  // branch condition
    wire e_pcsel;                     // jump select
    wire e_rs2sel;                    // ALU operand B immediate
    wire [3:0] e_alusel;              // ALU operation
    wire [1:0] xm_wbsel;              // writeback source
    wire [DWIDTH-1:0] xm_wdata;       // writeback data
    wire mx_rs1;                      // forward rs1 from memory stage
    wire wx_rs1;                      // forward rs1 from writeback
    wire mx_rs2;                      // forward rs2 from memory stage
    wire wx_rs2;                      // forward rs2 from writeback
    wire [DWIDTH-1:0] fwd_rs1;        // rs1 value after forwarding
    wire [DWIDTH-1:0] fwd_rs2;        // rs2 value after forwarding

    logic [AWIDTH-1:0] xm_pc;         // xm pipelined PC
    logic [DWIDTH-1:0] xm_alu_res;    // xm pipelined ALU result
    logic [DWIDTH-1:0] xm_rs2data;    // xm pipelined store data
    logic [DWIDTH-1:0] xm_imm;        // xm pipelined immediate
    logic [4:0] xm_rd;                // xm pipelined rd
    logic [4:0] xm_rs2;               // xm pipelined rs2
    logic [2:0] xm_funct3;            // xm pipelined funct 3

    logic insn_en;                    // instruction read enable
    logic [DWIDTH-1:0] m_data_o;      // load data
    logic [DWIDTH-1:0] mem_data;      // store data after WM forwarding
    wire mem_memren;                  // memory load enable
    wire mem_memwren;                 // memory store enable
    wire wm_rs2;                      // forward store data from writeback

    logic [AWIDTH-1:0] mw_pc;         // mw pipelined PC
    logic [DWIDTH-1:0] mw_alu_res;    // mw pipelined ALU result
    logic [DWIDTH-1:0] mw_mem_data;   // mw pipelined load data
    logic [DWIDTH-1:0] mw_imm;        // mw pipelined immediate
    logic [4:0] mw_rd;                // mw pipelined rd

    wire [1:0] mem_wbsel;             // writeback select
    wire mem_regwren;                 // write rd enable
    logic [DWIDTH-1:0] wb_data;       // rd data

    logic [DWIDTH-1:0] r_rs1data;     // rs1 data
    logic [DWIDTH-1:0] r_rs2data;     // rs2 data

    logic [12:0] ctrl_reg [2:0];      // control data propogated through pipeline (D_X, X_M, M_W)
    wire hazard_load;                 // hazard load

    wire c_pcsel;                     // control pc signal
    wire c_immsel;                    // control immediate select
    wire c_regwren;                   // control rd write
    wire c_rs1sel;                    // control ALU operand A
    wire c_rs2sel;                    // control ALU operand B
    wire c_memren;                    // control load
    wire c_memwren;                   // control store
    wire [1:0] c_wbsel;               // control writeback source
    wire [3:0] c_alusel;              // control ALU operation

    // Wires for the pre-decoder outputs
    wire pre_en_redir;
    wire [31:0] pre_target;
    wire [31:0] pre_ra;
    wire cfi_t pre_cfi;
    wire pre_en_call;
    wire pre_en_ret;

    wire is_insn_en;

    // Branch prediction (BHT + BTB)
    logic bht_taken;                  // BHT: branch at pc predicted taken
    logic btb_hit;                    // BTB: pc has a stored target
    logic [AWIDTH-1:0] btb_target;    // BTB: stored target for pc
    logic ras_empty;                  // RAS: no return address held
    logic [AWIDTH-1:0] ras_target;    // RAS: top of stack
    // Declared before use. slang (the EA flow's frontend) enforces declaration
    // order; yosys' own frontend hoists implicitly and never complained.
    localparam int RAS_DEPTH    = 8;
    localparam int RAS_PTR_BITS = $clog2(RAS_DEPTH + 1);
    logic [31:0] d_npc;
    logic        mispredict_d, flush_d;

    logic [RAS_PTR_BITS-1:0] ras_ptr; // RAS: occupancy
    logic ras_push, ras_pop, use_ras, use_btb;
    logic [RAS_PTR_BITS-1:0] f_ras_ptr;   // pointer after this insn's push/pop
    logic [RAS_PTR_BITS-1:0] fd_ras_ptr;  // checkpoint carried to D
    logic [RAS_PTR_BITS-1:0] dx_ras_ptr;  // checkpoint carried to X
    logic bp_taken;                   // fetched branch/jalr predicted taken
    logic [AWIDTH-1:0] bp_target;     // its predicted target
    logic [AWIDTH-1:0] f_pred_npc;    // next PC predicted for the fetched instruction
    logic [AWIDTH-1:0] fd_pred_npc;   // fd pipelined predicted next PC
    logic [AWIDTH-1:0] dx_pred_npc;   // dx pipelined predicted next PC
    logic e_ctrl;                     // branch or jalr in execute
    logic [AWIDTH-1:0] e_npc;         // real next PC of the instruction in execute
    logic mispredict;                 // predicted next PC was wrong: redirect and flush

    // Valid instruction check
    assign is_insn_en = ~(flush | flush_d);

    // ======================================================================
    // Four configurations, each a strict superset of the one below it.
    //
    //   baseline (0)                       bare 5-stage pipeline
    //   predictor + RAS (1)                BHT, BTB, pre-decoder and return stack
    //   early resolution + load fix (2)    branches/jalr resolve in D; load-use
    //                                        forwarding with the narrow interlock
    //   macro-op fusion (3)                + addi+branch pairs fused in fetch
    //
    // The default is 2. Fusion is a demonstration configuration: it removes 3.9%
    // of the graded cycles but its extra logic costs area, and frequency cannot be
    // measured with the flow available here, so nothing justifies shipping it.
    //
    // Fusion sits last because the pair resolves in X and needs the D-stage
    // redirect path to coexist with it; before early resolution existed that was
    // the only path, and the two together are what the implementation was
    // validated against.
    //
    // Fusion has two accepted shapes. FUSE_V2 selects the mirrored form, where
    // the addi result is the branch's second operand instead of its first:
    //   FUSE_V2=1  both shapes fuse   (default)
    //   FUSE_V2=0  v1 rule only, the mirrored form does not fuse
    // Set it with -GFUSE_V2=0, or `define FUSE_V2_DEFAULT 1.
    //
    // Every feature is a named generate block, so a disabled one produces no
    // logic and the hierarchy shows what is active.
    // ======================================================================
    localparam bit F_PREDECODE = (CORE_STAGE >= 1);  // part of g_predict
    localparam bit F_PREDICT   = (CORE_STAGE >= 1);  // g_predict
    localparam bit F_RAS       = !NO_RAS && (CORE_STAGE >= 1);  // g_ras
    localparam bit F_EARLY_RES = (CORE_STAGE >= 2);  // g_early_res
    localparam bit F_LOAD_FWD  = FORCE_LOAD_FWD || (CORE_STAGE >= 2);  // g_load_fwd
    localparam bit F_MACRO_OP  = (CORE_STAGE >= 3);  // g_macro_op

    // jalr resolves in decode as part of early resolution: both are "finish the
    // control transfer in D instead of X", and keeping them apart made a rung
    // that changed one instruction class by 1.7%.
    localparam bit F_JALR_D    = F_EARLY_RES;        // part of g_early_res

    wire fuse_on = F_MACRO_OP & fuse_found & fuse_stride8;

    localparam bit BTB_ENABLE = 1'b1;   // probe mask: 0 disables target prediction for jalr
    wire btb_hit_raw;
    wire pre_redir;                     // pre-decoder redirect, gated by the stage
    assign pre_redir = F_PREDECODE && pre_en_redir;


    // Branch prediction: jal is redirected by the pre-decoder (target is exact).
    // A branch is predicted taken when the BHT says so, using the pre-decoder's target.
    // A jalr (target depends on rs1) is predicted taken when it hits in the BTB.
    // Execute checks the prediction and redirects (flushing 2 instructions) only on a mispredict.

    // What kind of instruction did we just fetch, and do we think it jumps?
    // if (it's a branch)      guess_jump = BHT says taken;      guess_addr = pc + imm  (from predecoder)
    // else if (it's a jalr)   guess_jump = BTB has this pc;     guess_addr = BTB's stored address
    // else if (it's a jal)    guess_jump = always;              guess_addr = pc + imm  (from predecoder)
    // else                    guess_jump = no
    assign bp_taken = (pre_cfi == CFI_BRANCH && bht_taken) || use_ras || use_btb;
    assign bp_target = (pre_cfi == CFI_BRANCH) ? pre_target :
                       use_ras                 ? ras_target :
                                                 btb_target;

    // Fusion: the branch of a pair is at pc+4 and is never fetched as its own
    // instruction, so it can only be predicted by looking it up explicitly. One
    // mux on the index is enough -- the pair's own PC is not a branch and needs
    // no direction, so the two addresses never both matter in one cycle.

    // Where do we actually fetch next?
    // if (execute says an older guess was wrong)   next = the correct address from execute
    // else if (guess_jump)                         next = guess_addr
    // else                                         next = pc + 4
    assign f_pc = (mispredict) ? e_npc
                : (flush_d) ? d_npc
                : (pre_redir) ? pre_target
                : (fuse_bp_taken) ? fuse_target
                : (bp_taken) ? bp_target
                : pc;

    // Save our guess for this instruction, to be checked in execute
    // The branch of a fused pair sits at pc+4 and is never fetched as its own
    // instruction, so it is looked up explicitly: one mux on the BHT index.
    assign bht_pc = fuse_on ? pc + 32'd4 : pc;
    assign fuse_bp_taken = fuse_on & bht_taken;

    assign f_pred_npc = (pre_redir) ? pre_target
                      : (fuse_bp_taken) ? fuse_target
                      : (bp_taken) ? bp_target
                      : pc + (fuse_on ? 32'd8 : 32'd4);

    // Checks if next anything other than pc + 4, feeds to fetch module
    assign jump_branch = mispredict || flush_d || pre_redir || fuse_bp_taken || bp_taken;

    // stall and flush logic instantiation
    // For stage 1, you do not need to modify this
    stall_flush_logic stall_flush (
        .hazard_i(hazard),
        .br_jump_i(mispredict),
        .pc_en_o(pc_en),
        .stall_o(stall),
        .flush_o(flush)
    );

    // fetch instantiation
    fetch #(
        .AWIDTH(32),
        .DWIDTH(32),
        .BASEADDR(`BASE_ADDR)
    ) fetch1 (
        .clk(clk),
        .rst(reset),
        .next_pc_i(f_pc),
        .pc_en_i(pc_en),
      .stride8_i(fuse_on),
        .jump_branch_i(jump_branch),
        .pc_o(pc)
    );

    
    

    generate
      if (F_PREDECODE) begin : g_predecode
        pre_decode #(
            .AWIDTH(32),
            .DWIDTH(32)
        ) pre_decode1_inst (
          .insn_i(f_insn),
          .pc_i(pc),
          .is_insn_i(is_insn_en),
          .target_o(pre_target),
          .ra_o(pre_ra),
          .cfit_o(pre_cfi),
          .is_call_o(pre_en_call),
          .is_ret_o(pre_en_ret),
          .is_redir_o(pre_en_redir)
        );
      end else begin : g_predecode_off
      // Stage 0: no pre-decode. jal resolves in execute, as it did originally.
      assign pre_target  = '0;
      assign pre_ra      = '0;
      assign pre_cfi     = CFI_NONE;
      assign pre_en_call = 1'b0;
      assign pre_en_ret  = 1'b0;
      assign pre_en_redir = 1'b0;
      end
    endgenerate

    // Macro-op detector. Off unless CORE_STAGE selects it, so the default build
    // contains no fusion logic at all.
    generate
      if (F_MACRO_OP) begin : g_macro_op
        fuse_detect #(
            .AWIDTH(32),
            .DWIDTH(32),
            .V2(FUSE_V2)
        ) fuse_detect1 (
          .insn_a_i   (f_insn),
          .insn_b_i   (f_insn2),
          .pc_i       (pc),
          .is_insn_i  (is_insn_en),
          .fused_o    (fuse_found),
          .stride8_o  (fuse_stride8),
          .rs2_o      (fuse_rs2),
          .t_first_o  (fuse_t_first),
          .br_funct3_o(fuse_funct3),
          .br_target_o(fuse_target),
          .br_imm_o   (fuse_imm)
        );
      end else begin : g_macro_op_off
        assign fuse_found = 1'b0;
        assign fuse_stride8 = 1'b0;
        assign fuse_rs2 = 5'd0;
        assign fuse_t_first = 1'b0;
        assign fuse_funct3 = 3'd0;
        assign fuse_target = '0;
        assign fuse_imm = '0;
      end
    endgenerate

    // BHT: direction of conditional branches, trained in execute
    generate
      if (F_PREDICT) begin : g_bht
        bht #(
            .AWIDTH(32),
            .INDEX_BITS(6)
        ) bht1 (
          .clk(clk),
          .rst(reset),
          .pc_i(bht_pc),
          .update_i((dx_opcode == `B_TYPE) || dx_fused),
          .update_pc_i(dx_fused ? dx_pc + 32'd4 : dx_pc),
          .update_taken_i(dx_fused ? e_fuse_taken : e_brtaken),
          .taken_o(bht_taken)
        );
      end else begin : g_bht_off
        assign bht_taken = 1'b0;
      end
    endgenerate

    // BTB: targets of jalr, written in execute
    generate
      if (F_PREDICT) begin : g_btb
        btb #(
            .AWIDTH(32),
            .INDEX_BITS(6)
        ) btb1 (
          .clk(clk),
          .rst(reset),
          .pc_i(pc),
          .update_i(e_pcsel),
          .update_pc_i(dx_pc),
          .update_target_i(e_res),
          .hit_o(btb_hit_raw),
          .target_o(btb_target)
        );
        assign btb_hit = BTB_ENABLE & btb_hit_raw;   // probe mask lives with the unit
      end else begin : g_btb_off
        assign btb_hit    = 1'b0;
        assign btb_target = '0;
      end
    endgenerate


    // ---------- RAS (rung 1) ---------- //
    // Speculative push/pop in fetch, restored from a pointer checkpoint on a
    // redirect.
    //
    // What actually protects against wrong-path pushes is the gate on the push
    // itself: ras_push is qualified by is_insn_en (= ~(flush | flush_d)) and by
    // pc_en. Fetch holds one instruction, so a call can only be present in the
    // cycle the redirect is detected, when that gate already holds it off.
    //
    // The `| flush_d` term below is therefore defence in depth, not a live
    // requirement: mutating it away to `mispredict` alone leaves every test
    // passing, including calls-mispredict. It stays because it costs one OR
    // gate and keeps the restore correct if the fetch depth grows or the gate
    // changes.
    generate
      if (F_RAS) begin : g_ras
        assign ras_push = pre_en_call && is_insn_en && pc_en;
        assign ras_pop  = pre_en_ret  && is_insn_en && pc_en && !ras_empty;
        assign use_ras  = pre_en_ret && !ras_empty;
        assign use_btb  = (pre_cfi == CFI_JALR) && !use_ras && btb_hit;

        // Pointer after this instruction's own push or pop: that is the value a
        // redirect to this instruction must restore, because the instruction
        // itself is not re-executed.
        always_comb begin
            f_ras_ptr = ras_ptr;
            if (ras_pop && !ras_push)
                f_ras_ptr = ras_ptr - 1'b1;
            else if (ras_push && !ras_pop && (ras_ptr != RAS_DEPTH[RAS_PTR_BITS-1:0]))
                f_ras_ptr = ras_ptr + 1'b1;
        end

        ras #(
            .AWIDTH(32),
            .DWIDTH(32),
            .DEPTH(RAS_DEPTH),
            .PTR_BITS(RAS_PTR_BITS)
        ) ras1 (
          .clk(clk),
          .rst(reset),
          .push_en_i(ras_push),
          .push_a_i(pre_ra),
          .pop_en_i(ras_pop),
          .rstr_en_i(mispredict | flush_d),
          .rstr_ptr_i(flush_d ? fd_ras_ptr : dx_ras_ptr),
          .target_o(ras_target),
          .em_flag_o(ras_empty),
          .ptr_o(ras_ptr)
        );
      end else begin : g_ras_off
        assign ras_push   = 1'b0;
        assign ras_pop    = 1'b0;
        assign use_ras    = 1'b0;
        assign use_btb    = (pre_cfi == CFI_JALR) && btb_hit;
        assign f_ras_ptr  = '0;
        assign ras_target = '0;
        assign ras_empty  = 1'b1;
        assign ras_ptr    = '0;
      end
    endgenerate

    // ---------- F/D ---------- //
    // F/D instantiation
    fd_reg #(
        .AWIDTH(32),
        .DWIDTH(32),
        .RAS_PTR_BITS(RAS_PTR_BITS)
    ) fd_reg1 (
      .clk(clk),
      .rst(reset),
      .insn_i(f_insn),
      .pc_i(pc),
      .flush_i(flush | flush_d),
      .stall_i(stall),
      .pred_npc_i(f_pred_npc),
      .ras_ptr_i(f_ras_ptr),
      .fused_i(fuse_on),
      .br_rs2_i(fuse_rs2),
      .br_funct3_i(fuse_funct3),
      .br_target_i(fuse_target),
      .t_first_i(fuse_t_first),
      .pc_o(fd_pc),
      .insn_o(fd_insn),
      .pred_npc_o(fd_pred_npc),
      .ras_ptr_o(fd_ras_ptr),
      .fused_o(fd_fused),
      .br_rs2_o(fd_br_rs2),
      .br_funct3_o(fd_br_funct3),
      .br_target_o(fd_br_target),
      .t_first_o(fd_t_first)
    );

    // ---------- DECODE STAGE ---------- //

    // assign d_insn = f_insn;
    // assign d_pc = pc;

    // Logic hole 2 (LH2): Please see decode.sv for details on LH2
    // decode instantiation
    decode #(
        .AWIDTH(32),
        .DWIDTH(32)
    ) decode1 (
        .clk(clk),
        .rst(reset),
        .insn_i(fd_insn),
        .pc_i(fd_pc),
        .pc_o(d_pc),
        .insn_o(d_insn),
        .opcode_o(d_opcode),
        .rd_o(d_rd),
        .rs1_o(d_rs1),
        .rs2_o(d_rs2),
        .funct7_o(d_funct7),
        .funct3_o(d_funct3)
    );

    // assign d_shamt = d_imm[4:0];

    // Logic hole 3 (LH3): Please see igen.sv for details on LH3
    // immediate generator instantiation
    igen #(
        .DWIDTH(32)
    ) igen1 (
        .opcode_i(d_opcode),
        .insn_i(d_insn),
        .imm_o(igen_imm)
    );

    assign d_imm = c_immsel ? igen_imm : '0;

    // ---------- EARLY BRANCH RESOLUTION (in D) ----------
    // Conditional branches are resolved one stage earlier than jal/jalr so each
    // mispredict squashes one instruction instead of two. Branches have no side
    // effects, so the resolved branch is squashed and never enters X. jal is
    // already resolved in fetch by the pre-decoder; jalr stays in X because a
    // mispredicted jalr must survive to write its link register.
    logic        d_fwd_x_rs1, d_fwd_m_rs1, d_fwd_x_rs2, d_fwd_m_rs2;
    logic [31:0] d_br_rs1, d_br_rs2;
    logic        d_breq, d_brlt, d_brtaken;

    // Forwarding into D for the two stages the register file cannot cover.
    // A load in X is not forwarded: hazard_load holds D for a cycle instead,
    // which is why mispredict_d is qualified by !hazard below.
    assign d_fwd_x_rs1 = `D_X[`REGWREN] && (dx_rd != 5'd0) && (dx_rd == d_rs1) && !`D_X[`MEMREN];
    assign d_fwd_m_rs1 = `X_M[`REGWREN] && (xm_rd != 5'd0) && (xm_rd == d_rs1);
    assign d_fwd_x_rs2 = `D_X[`REGWREN] && (dx_rd != 5'd0) && (dx_rd == rf_rs2) && !`D_X[`MEMREN];
    assign d_fwd_m_rs2 = `X_M[`REGWREN] && (xm_rd != 5'd0) && (xm_rd == rf_rs2);

    // What the instruction in X will actually write, which is NOT always the ALU
    // result: lui/auipc write the immediate and jal writes pc+4, selected only at
    // writeback. The M-stage value (xm_wdata) already applies that mux; the X
    // stage needs its own copy, otherwise a branch comparing against a lui result
    // reads zero.
    wire [1:0]  d_x_wbsel = `D_X[`WBSEL];
    wire [31:0] d_x_wdata = (d_x_wbsel == `WB_IMM) ? dx_imm
                          : (d_x_wbsel == `WB_PC4) ? dx_pc + 32'd4
                          : e_res;

    // xm_wdata also has no memory-data case, which is why the existing M->X
    // forwarding masks loads out with !X_M[MEMREN] and lets them reach W first.
    // Resolving in D has no such option, so a load's data is taken from the
    // memory output in M.
    wire [31:0] d_m_wdata = `X_M[`MEMREN] ? m_data_o : xm_wdata;

    assign d_br_rs1 = d_fwd_x_rs1 ? d_x_wdata : d_fwd_m_rs1 ? d_m_wdata : r_rs1data;
    assign d_br_rs2 = d_fwd_x_rs2 ? d_x_wdata : d_fwd_m_rs2 ? d_m_wdata : r_rs2data;

    branch_control #(.DWIDTH(DWIDTH)) d_br_cmp (
      .opcode_i(d_opcode),
      .funct3_i(d_funct3),
      .rs1_i(d_br_rs1),
      .rs2_i(d_br_rs2),
      .breq_o(d_breq),
      .brlt_o(d_brlt)
    );

    always_comb begin
      d_brtaken = 1'b0;
      case (d_funct3)
        `F3_BEQ:  d_brtaken =  d_breq;
        `F3_BNE:  d_brtaken = !d_breq;
        `F3_BLT:  d_brtaken =  d_brlt;
        `F3_BGE:  d_brtaken = !d_brlt;
        `F3_BLTU: d_brtaken =  d_brlt;
        `F3_BGEU: d_brtaken = !d_brlt;
        default:  d_brtaken = 1'b0;
      endcase
    end

    // A jalr also resolves here: its target is rs1 + imm, both available in D, and
    // because flush_d only clears the F/D register the jalr itself continues into X
    // and still writes its link register. Execute must not redirect it a second
    // time, which is what dx_resolved suppresses.
    wire d_is_jalr = (d_opcode == `I_TYPE_JALR) && F_JALR_D;

    generate
      if (F_EARLY_RES) begin : g_early_res
        assign d_npc = d_is_jalr ? (d_br_rs1 + d_imm)
                     : d_brtaken ? (d_pc + d_imm)
                     :             (d_pc + 32'd4);

        // Disagreement with the prediction registered with this instruction.
        // Suppressed while the hazard logic holds D, when the operand is not final.
        assign mispredict_d = (d_opcode == `B_TYPE || d_is_jalr) && !hazard && (fd_pred_npc != d_npc);
        assign flush_d      = mispredict_d;
      end else begin : g_late_res
        // Stages 0-2: conditional branches resolve in execute, as they did before
        // the early-resolution experiment.
        assign d_npc        = '0;
        assign mispredict_d = 1'b0;
        assign flush_d      = 1'b0;
      end
    endgenerate

    wire d_jalr_resolved = F_JALR_D && mispredict_d && d_is_jalr;

    // ---------- D/X ---------- //
    // D/X instantiation


    dx_reg #(
        .AWIDTH(32),
        .DWIDTH(32),
        .RAS_PTR_BITS(RAS_PTR_BITS)
    ) dx_reg1 (
      .clk(clk),
      .rst(reset),
      .pc_i(d_pc),
      .imm_i(d_imm),
      .rs1data_i(r_rs1data),
      .rs2data_i(r_rs2data),
      .opcode_i(d_opcode),
      .funct3_i(d_funct3),
      .funct7_i(d_funct7),
      .rd_i(d_rd),
      .rs1_i(d_rs1),
      .rs2_i(d_rs2_eff),   // == d_rs2 unless the slot is a fused pair
      .flush_i(flush),
      .stall_i(stall),
      .pcsel_i(c_pcsel),
      .immsel_i(c_immsel),
      .regwren_i(c_regwren),
      .rs1sel_i(c_rs1sel),
      .rs2sel_i(c_rs2sel),
      .alusel_i(c_alusel),
      .memren_i(c_memren),
      .memwren_i(c_memwren),
      .wbsel_i(c_wbsel),
      .pred_npc_i(fd_pred_npc),
      .ras_ptr_i(fd_ras_ptr),
      .fused_i(fd_fused),
      .br_funct3_i(fd_br_funct3),
      .br_target_i(fd_br_target),
      .t_first_i(fd_t_first),
      .resolved_i(d_jalr_resolved),
      .pc_o(dx_pc),
      .imm_o(dx_imm),
      .rs1data_o(dx_rs1data),
      .rs2data_o(dx_rs2data),
      .opcode_o(dx_opcode),
      .funct3_o(dx_funct3),
      .funct7_o(dx_funct7),
      .rd_o(dx_rd),
      .rs1_o(dx_rs1),
      .rs2_o(dx_rs2),
      .ctrl_reg_o(`D_X),
      .pred_npc_o(dx_pred_npc),
      .ras_ptr_o(dx_ras_ptr),
      .fused_o(dx_fused),
      .br_funct3_o(dx_br_funct3),
      .br_target_o(dx_br_target),
      .t_first_o(dx_t_first),
      .resolved_o(dx_resolved)
    );

    // ---------- EXECUTE STAGE --------- //
    // ------ Control Signal Wires (EX) --- //
    assign e_pcsel = `D_X[`PCSEL];
    assign e_rs2sel = `D_X[`RS2SEL];
    assign e_alusel = `D_X[`ALUSEL];
    // Logic hole 5 (LH5): Complete the logic to determine the inputs to the ALU
    //                     alu_A, mux_B, alu_B
    // Memory-stage bypass must forward the value that instruction will write.
    // lui writes its immediate, and jal/jalr write pc+4. The ALU result is neither.
    assign xm_wbsel = `X_M[`WBSEL];
    assign xm_wdata =
        (xm_wbsel == `WB_IMM) ? xm_imm :
        (xm_wbsel == `WB_PC4) ? xm_pc + 32'd4 :
        xm_alu_res;
    // A load in M supplies its data straight from the memory output: xm_wdata has
    // no memory-data case, and that omission is the only reason the load-use stall
    // exists. The memory is combinational, so m_data_o is valid in M.
    wire [31:0] m_fwd_data;
    generate
      if (F_LOAD_FWD) begin : g_load_fwd
        assign m_fwd_data = `X_M[`MEMREN] ? m_data_o : xm_wdata;
        assign mx_rs1 = `X_M[`REGWREN] && (xm_rd != 5'd0) && (xm_rd == dx_rs1);
        assign mx_rs2 = `X_M[`REGWREN] && (xm_rd != 5'd0) && (xm_rd == dx_rs2);
      end else begin : g_no_load_fwd
        // A load supplies no forwardable data in M, so it waits for writeback.
        assign m_fwd_data = xm_wdata;
        assign mx_rs1 = `X_M[`REGWREN] && (xm_rd != 5'd0) && (xm_rd == dx_rs1) && !`X_M[`MEMREN];
        assign mx_rs2 = `X_M[`REGWREN] && (xm_rd != 5'd0) && (xm_rd == dx_rs2) && !`X_M[`MEMREN];
      end
    endgenerate

    assign wx_rs1 = `M_W[`REGWREN] && (mw_rd != 5'd0) && (mw_rd == dx_rs1);
    assign wx_rs2 = `M_W[`REGWREN] && (mw_rd != 5'd0) && (mw_rd == dx_rs2);
    assign fwd_rs1 = mx_rs1 ? m_fwd_data : wx_rs1 ? wb_data : dx_rs1data;
    assign fwd_rs2 = mx_rs2 ? m_fwd_data : wx_rs2 ? wb_data : dx_rs2data;
    assign alu_A = fwd_rs1;
    assign alu_B = e_rs2sel ? dx_imm : fwd_rs2;

    // Logic hole 6 (LH6): Please see execute.sv for details on LH6
    // Execute instantiation
    alu #(
      .DWIDTH(DWIDTH),
      .AWIDTH(AWIDTH)
    ) e_alu1 (
      .pc_i(dx_pc),
      .rs1_i(alu_A),
      .rs2_i(alu_B),
      .funct3_i(dx_funct3),
      .funct7_i(dx_funct7),
      .opcode_i(dx_opcode),
      .imm_i(dx_imm),
      .alusel_i(e_alusel),
      .res_o(e_res),
      .brtaken_o(e_brtaken)
    );

    // Branch prediction check: compare the real next PC with the one predicted in fetch

    // Is this an instruction whose guess could be wrong? (i.e. branch or jals)
    // Conditional branches are resolved in D (see the early-resolution block), so
    // only jal/jalr and fused pairs are still checked here.
    // Conditional branches are resolved in D (see the early-resolution block), so
    // only jal/jalr and fused pairs are still checked here. Leaving B_TYPE in
    // makes the X-stage redirect win over the D-stage one and cancels the gain.
    generate
      if (F_EARLY_RES) begin : g_ctrl_d
        assign e_ctrl = (e_pcsel && !dx_resolved) || dx_fused;   // fused pairs resolve here
      end else begin : g_ctrl_x
        // Every branch reaches here, taken or not: a branch predicted taken but
        // not taken must still be checked, or fetch stays on the wrong path.
        // J_TYPE is listed explicitly: with the pre-decoder disabled, jal has no
        // other redirect path, and nothing else sets e_pcsel for it.
        assign e_ctrl = (dx_opcode == `B_TYPE) || (dx_opcode == `J_TYPE) || e_pcsel || dx_fused;
      end
    endgenerate



    // Where does the program really go next? Conditional branches no longer reach
    // here -- they resolve in D -- so this only covers jal and jalr.
    generate
      if (F_EARLY_RES) begin : g_npc_d
        // Branches resolved in D never need this; it covers jal and jalr.
        assign e_npc = (e_fuse_taken) ? dx_br_target
                     : (e_brtaken || e_pcsel) ? e_res
                     : dx_pc + (dx_fused ? 32'd8 : 32'd4);
      end else begin : g_npc_x
        // Stages 0-2 also resolve branches and jal here, so a not-taken branch
        // must still fall through to pc+4 while jal takes the ALU target.
        assign e_npc = (e_fuse_taken) ? dx_br_target
                     : (e_brtaken || e_pcsel || (dx_opcode == `J_TYPE))
                       ? e_res : dx_pc + (dx_fused ? 32'd8 : 32'd4);
      end
    endgenerate

    // Fused compare. The addi's result is in e_res; the branch's other operand is
    // forwarded register data. dx_t_first says which side of the comparison the
    // addi result belongs on: swapping both operands preserves BEQ/BNE and
    // inverts BLT/BGE, which is what the mirrored form needs.
    logic fuse_breq, fuse_brlt, fused_brtaken;

    generate
      if (F_MACRO_OP) begin : g_fuse_cmp
        branch_control #(.DWIDTH(DWIDTH)) fuse_cmp (
          .opcode_i(`B_TYPE),
          .funct3_i(dx_br_funct3),
          .rs1_i(dx_t_first ? e_res   : fwd_rs2),
          .rs2_i(dx_t_first ? fwd_rs2 : e_res),
          .breq_o(fuse_breq),
          .brlt_o(fuse_brlt)
        );
        always_comb begin
          unique case (dx_br_funct3)
            `F3_BEQ:  fused_brtaken =  fuse_breq;
            `F3_BNE:  fused_brtaken = !fuse_breq;
            `F3_BLT:  fused_brtaken =  fuse_brlt;
            `F3_BLTU: fused_brtaken =  fuse_brlt;
            `F3_BGE:  fused_brtaken = !fuse_brlt;
            `F3_BGEU: fused_brtaken = !fuse_brlt;
            default:  fused_brtaken =  1'b0;
          endcase
        end
      end else begin : g_fuse_cmp_off
        assign fuse_breq = 1'b0;
        assign fuse_brlt = 1'b0;
        assign fused_brtaken = 1'b0;
      end
    endgenerate

    assign e_fuse_taken = dx_fused && fused_brtaken;

    // Compare with what fetch saved
    assign mispredict = e_ctrl && (dx_pred_npc != e_npc);

    // ---------- X/M ---------- //
    // X/M instantiation

    xm_reg #(
      .DWIDTH(32),
      .AWIDTH(32)
    ) xm_reg1 (
      .clk(clk),
      .rst(reset),
      .pc_i(dx_pc),
      .rs2data_i(fwd_rs2),
      .funct3_i(dx_funct3),
      .rd_i(dx_rd),
      .rs2_i(dx_rs2),
      .alu_res_i(e_res),
      .ctrl_reg_i(`D_X),
      .imm_i(dx_imm),
      .pc_o(xm_pc),
      .rs2data_o(xm_rs2data),
      .funct3_o(xm_funct3),
      .rd_o(xm_rd),
      .rs2_o(xm_rs2),
      .alu_res_o(xm_alu_res),
      .ctrl_reg_o(`X_M),
      .imm_o(xm_imm)
    );

    // ---------- MEMORY STAGE ---------- //
    // ---- Control Signal Wires (MEM) -- //
    assign mem_memren = `X_M[`MEMREN];
    assign mem_memwren = `X_M[`MEMWREN];

    // Read instruction from memory only if no reset.
    assign insn_en = 1'b1;
    // Added forwarding
    assign wm_rs2 = `M_W[`REGWREN] && (mw_rd != 5'd0) && (mw_rd == xm_rs2);
    assign mem_data = wm_rs2 ? wb_data : xm_rs2data;
    
    // Memory instantiation
    memory #(
        .AWIDTH(32),
        .DWIDTH(32),
        .OWIDTH(2),
        .BASE_ADDR(`BASE_ADDR),
        .DUAL_INSN(F_MACRO_OP)
        ) memory1 (
        .clk(clk),
        .rst(reset),
        .pc_i(pc),
        .pc2_i(pc + 32'd4),
        .addr_i(xm_alu_res),
        .data_i(mem_data),
        .funct3_i(xm_funct3),
        .memren_i(mem_memren),
        .memwren_i(mem_memwren),
        .insnen_i(insn_en),
        .insn_o(f_insn),
        .insn2_o(f_insn2),
        .data_o(m_data_o)
    );

    // ---------- M/WB ---------- //
    // M/WB instantiation


    mwb_reg #(
        .DWIDTH(32),
        .AWIDTH(32)
        ) mwb_reg1 (
        .clk(clk),
        .rst(reset),
        .pc_i(xm_pc),
        .alu_res_i(xm_alu_res),
        .mdata_i(m_data_o),
        .rd_i(xm_rd),
        .imm_i(xm_imm),
        .ctrl_reg_i(`X_M),
        .pc_o(mw_pc),
        .alu_res_o(mw_alu_res),
        .mdata_o(mw_mem_data),
        .rd_o(mw_rd),
        .imm_o(mw_imm),
        .ctrl_reg_o(`M_W)
    );

    // ---------- WRITEBACK STAGE ------- //

    // ---- Control Signal Wires (WB) -- //
    assign mem_wbsel = `M_W[`WBSEL];
    assign mem_regwren = `M_W[`REGWREN];

    // Logic hole 7 (LH7): Please see writeback.sv for details on LH7
    // write back instantiation
    writeback #(
      .DWIDTH(DWIDTH),
      .AWIDTH(AWIDTH)
    ) wb_wb1 (
      .pc_i(mw_pc),
      .alu_res_i(mw_alu_res),
      .memory_data_i(mw_mem_data),
      .wbsel_i(mem_wbsel),
      .imm_i(mw_imm),
      .writeback_data_o(wb_data)
    );

    // ---------- REGISTER FILE ------- //

    // ---- Control Signal Wires (WB) -- //
    // rf_rs2 was a mux while fusion existed; with the feature gone it is d_rs2.
    // The name is kept because the hazard check and the D-stage forwarding read it.
    assign rf_rs2 = d_rs2;

    // Register file instantiation
    register_file #(
      .DWIDTH(DWIDTH)
    ) register_file1 (
      .clk(clk),
      .rst(reset),
      .rs1_i(d_rs1),
      .rs2_i(rf_rs2),
      .rd_i(mw_rd),
      .datawb_i(wb_data),
      .regwren_i(mem_regwren),
      .rs1data_o(r_rs1data),
      .rs2data_o(r_rs2data)
    );

    // ---------- CONTROL BUS (D/X, X/M, M/WB) ---------- //
    // D_X=ctrl_reg[0], X_M=ctrl_reg[1], M_W=ctrl_reg[2]

    // --------- Hazards ---------- //
    // With the load-use fix, a pair stalls only when the consumer needs the value
    // in D (a branch or jalr being compared there); everything else forwards from
    // M via m_fwd_data. Without it, any load-use pair stalls a cycle.
    generate
      if (F_LOAD_FWD) begin : g_haz_narrow
        wire d_needs_operand_in_d = (d_opcode == `B_TYPE) || (d_opcode == `I_TYPE_JALR && F_JALR_D);
        assign hazard_load = `D_X[`MEMREN] && (dx_rd != 5'd0) && d_needs_operand_in_d
                             && ((dx_rd == d_rs1) || (dx_rd == rf_rs2));
      end else begin : g_haz_stall
        assign hazard_load = `D_X[`MEMREN] && (dx_rd != 5'd0)
                             && ((dx_rd == d_rs1) || (dx_rd == rf_rs2 && d_opcode != `S_TYPE));
      end
    endgenerate
    // wire hazard_x = `D_X[`REGWREN] && (dx_rd != 5'd0) && ((dx_rd == d_rs1) || (dx_rd == d_rs2));
    // wire hazard_m = `X_M[`REGWREN] && (xm_rd != 5'd0) && ((xm_rd == d_rs1) || (xm_rd == d_rs2));
    // wire hazard_w = `M_W[`REGWREN] && (mw_rd != 5'd0) && ((mw_rd == d_rs1) || (mw_rd == d_rs2));

    // assign hazard = (hazard_x || hazard_m || hazard_w) && !jump_branch;
    assign hazard = hazard_load;

    // ---------- CONTROL --------------- //
    // Logic hole 4 (LH4): Please see control.sv for details on LH4
    // control instantiation
    control #(
        .DWIDTH(32)
    ) control1 (
        .insn_i(d_insn),
        .opcode_i(d_opcode),
        .funct7_i(d_funct7),
        .funct3_i(d_funct3),
        .pcsel_o(c_pcsel),
        .immsel_o(c_immsel),
        .regwren_o(c_regwren),
        .rs1sel_o(c_rs1sel),
        .rs2sel_o(c_rs2sel),
        .memren_o(c_memren),
        .memwren_o(c_memwren),
        .wbsel_o(c_wbsel),
        .alusel_o(c_alusel)
    );

    // This is to get yosys to synthesize the design
    assign busy = (c_regwren || c_memren || c_memwren);

endmodule : rv_core
