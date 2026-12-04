# CTRL-ALT-ELITE — EECS 4201 RISC-V core

5-stage in-order RV32I core (SystemVerilog). RTL in `starter_code/code/`,
verification in `starter_code/verif/` (Verilator + gtkwave).

## Critical: project methodology — read before any RTL/test work

Before ANY work on this core (RTL, testbenches, waveform analysis, results
logging), use your Read tool to load:

`/Users/kylewilliamson/Library/Mobile Documents/com~apple~CloudDocs/Documents/York University/FWS26:27/F/EECS 4201/AGENTS.md`

That file is mandatory instruction for this project. It defines:

- **The experiment loop** — every structural decision gets 3–4
  functionally-equivalent implementations on separate branches
  (`feature/<feature>-vN-<style>`), each built, unit-tested, regression-tested
  against the frozen baseline, waveform-inspected, and logged in
  `experiments.md` before a winner is adopted. CPI deltas on passing tests
  are bugs, never noise.
- **Collaboration rules** — the user writes ALL RTL, testbenches, and
  waveform reading himself to learn. The AI acts as the senior engineer:
  module specs with reasoning, file/wiring maps with line references,
  testbench and waveform guidance, and pre-test review. The AI never writes
  design/test code unless explicitly asked for a reference snippet.

Load that file recursively on need — treat its content as overrides over any
default behavior.
