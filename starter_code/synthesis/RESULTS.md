# Synthesis results

Area is measured; frequency is not quoted, and this file says why. Everything
below was produced by yosys mapping the design to the sky130 standard-cell
library.

## Area

| configuration | what it contained | area (um^2) | cells |
|---|---|---|---|
| baseline | five-stage pipeline, ALU and memory bypass | 493,859 | 50,499 |
| + prediction and RAS | pre-decoder, BHT, BTB, return stack | 677,736 | 65,369 |
| **shipped** | + early resolution and load forwarding | **707,108** | 68,325 |
| demonstration | + macro-op fusion | 776,676 | 71,822 |

The first three rows are what the stage-4/5 discussion calls "stage 2/3" and
"latest": the earlier configuration is the pipeline with all bypass paths, the
latest adds the control-flow features. The fourth row was a demonstration build
and is not shipped.

The memory is 292,564 um^2 of the 675,540 measured for the design in an earlier
run, or 57 percent: it is inferred logic, a register array with a read
multiplexer tree, not a compiler macro.

## Timing

The synthesis-only flow times the mapped netlist with OpenSTA. It has no
placement, no wire capacitance and no buffering, so every net presents an
unbounded load. The report contains a `sky130_fd_sc_hd__dfrtp_1` flip-flop with
**93.93 ns** of clock-to-Q and an inverter with 26 ns. Neither is a property of
the library; they are what fanout does to an arc delay.

Decomposing the 141.7 ns critical path:

| component | time |
|---|---|
| one flip-flop driving an unbounded load | 94 ns |
| two gates driving unbounded loads | 34 ns |
| the remaining thirty-odd gates | 13 ns |

Load, not logic, accounts for 92 percent of the path. A frequency worth quoting
needs placement, a clock tree, routing and extracted parasitics:
`scripts/fmax_pnr.sh` places, buffers and times this design, and
`synthesis/librelane/config.yaml` runs the full flow. Both refuse to run
without their tools rather than report the unbuffered number.

## Critical path

The path is the decode-stage redirect loop:

```
register in decode
  -> branch comparator (decode resolves branches and jalr)
  -> next-PC multiplexer
  -> fetch register
  -> instruction-array read (the mux tree over 256 words)
  -> back to decode
```

That is consistent with the area split: the array's read path is inside the
loop, which is why the same path dominates every configuration and why the next
real improvement is a memory macro rather than another control-flow feature.

## Reproducing

```
make synth                # area, laptop flow (brew yosys)
scripts/fmax_pnr.sh       # place, buffer, time (EA machine, needs openroad)
librelane synthesis/librelane/config.yaml   # full signoff flow
```
