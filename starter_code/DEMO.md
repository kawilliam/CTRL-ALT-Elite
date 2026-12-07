# Stage 4 and 5 meeting guide

What the meetings ask for, and where each answer lives.

## Before the meeting

```
make test          # 75 tests
make measure       # cycles, CPI, overhead per folder
make tools         # what is installed, and what you lose without it
```

The repository is public and `main` carries the shipped design.

## Synthesis, area and timing

`synthesis/RESULTS.md` holds the area table for the earlier and latest
configurations, the timing caveat with its evidence, and the critical-path
description. Quote area; do not quote frequency from the synthesis-only flow.

## The five-minute demo

Everything below runs from `starter_code/`.

1. **The design in one picture.** Five stages, one instruction in flight;
   `verif/top_tb.sv` drives it and reports cycles, stalls, squashes and CPI.

2. **Prediction paying.** `predictable_loop`: a back-edge taken 39 times and not
   taken once.

   ```
   make run -C verif/ TEST_DIR=benchmarks/branch_tests TEST=predictable_loop
   ```
   377 cycles without prediction, 305 with; squashes fall 40 to 3.

3. **Prediction not paying.** `alternating`: the branch changes direction every
   iteration, so a 2-bit counter never settles. Squashes fall from 60 only to 23,
   which is the honest half of the demo.

4. **The worst case that does not move.** `no_branches`: 49 cycles, unchanged.
   A feature that helps when there is nothing to help with is measuring
   something else.

5. **The return stack.** `two_call_sites`: one callee reached from two callers,
   so one return instruction has two destinations and one BTB entry cannot hold
   both. 493 cycles without the stack, 449 with.

6. **The trace.** One line per cycle, from `+trace` on the simulation binary:

   ```
   cyc  24  pc=01000058  insn=00140413  flush=0 flush_d=1 mispred=0 stall=0
   ```

   `flush_d=1` on the cycle a redirect happens is the pipeline throwing away an
   instruction that should not have been fetched. Drop `+nodump` to get a VCD
   for a waveform view instead.

## Testbenches, and why each exists

| testbench | what it establishes | checks |
|---|---|---|
| `code/testbenches/alu_tb.sv` | ALU results and flags | 36 |
| `code/testbenches/branch_control_tb.sv` | comparator outcomes | 10 |
| `code/testbenches/igen_tb.sv` | immediate generation | 15 |
| `code/testbenches/stall_flush_logic_tb.sv` | stall and flush generation | 4 |
| `code/testbenches/writeback_tb.sv` | writeback selection | 5 |
| `code/testbenches/pre_decode_tb.sv` | target, call and return classification | 27 |
| `code/testbenches/ras_tb.sv` | push, pop, empty, saturating overflow, restore | 38 |
| `verif/top_tb.sv` | runs a program image, reports cycles/stalls/squashes | — |
| `verif/rv_official_tb.sv` | runs the official instruction tests | — |

Four testbenches that shipped with the course are not listed: `control_tb`,
`decode_tb`, `fetch_tb` and `pipeline_blocks_tb` describe a different port map
(`insn_o` on fetch, `imm_o` on decode, a `dx_reg` without `resolved_o`, and
`pcsel` asserted for `jal`). This core splits fetch from the instruction array,
resolves `jal` ahead of execute, and added `resolved_o` to suppress the second
redirect, so those four no longer describe it and were removed rather than
edited into agreement.

The pattern that matters in the answer: every feature suite has three programs
where the feature helps and one where it cannot, and the fourth is a control.
The RAS bench checks the two policies that are not obvious — the pointer
saturates at full instead of wrapping, and a pop at empty does not underflow —
because both prevent a wrong prediction from becoming silent corruption.

## Code samples that show the benefit

| what to show | where |
|---|---|
| feature masks and one-parameter selection | `feature/ras-stage`, `code/rv_core.sv` (the ladder branch) |
| the return stack in full | `feature/ras-stage`, `code/ras.sv` |
| resolution in decode | `code/rv_core.sv`, the decode-stage redirect block |
| load forwarding and the narrow interlock | `code/rv_core.sv`, `g_load_fwd` equivalent block |

On this branch the features are unconditional; the branch `feature/ras-stage`
keeps the selectable version, which is the one to show if a question is "how did
you measure that".
