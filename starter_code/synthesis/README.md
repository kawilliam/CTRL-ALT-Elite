# Synthesis scripts

Two scripts, deliberately separate, because they answer different questions.

| script | memory | numbers describe | artefacts |
|---|---|---|---|
| `synthesis.ys` | `code/main_memory.sv`, the real array | the full design | `synth.v`, `synth.json` |
| `synthesis_nomem.ys` | `synthesis/main_memory_bb.sv`, a port-identical blackbox | the pipeline logic only | `synth_nomem.v`, `synth_nomem.json` |

`fmax_sweep.sh` maps once and then brackets the clock period with OpenSTA. Set
`SCRIPT=synthesis/synthesis_nomem.ys` to sweep the pipeline-only build.

## Why the second script exists

`code/main_memory.sv` is a behavioural array written for simulation. Synthesised
as-is it becomes tens of thousands of flip-flops whose read path dominates the
critical path, so the resulting frequency describes the memory, not the
processor. A physical implementation would use an SRAM macro.

Blackboxing removes that array, which is useful for asking "how fast is the
pipeline logic?" — but the number that comes out is **not** the frequency of a
buildable core, because the load-to-use forwarding path runs memory output →
mux → ALU, and with the memory blackboxed that path starts at a blackbox port.

## Reporting rule

Never quote a `synthesis_nomem.ys` number as the core's frequency without
saying so. Either report both, or report the full-design number. The honest form
is: "pipeline logic meets P at X MHz with the memory assumed to close in one
cycle; the array as written does not meet it, and a macro would need to."

Keep the blackbox's ports in sync with `code/main_memory.sv`. A missing port
becomes a hierarchy error, which is the failure you want.

## Area on a laptop, without librelane

`synthesis/local_synth.sh [stage]` maps the design against the sky130
library with a plain `brew install yosys`, and records the area in
`synthesis/fmax.csv` where the analysis scripts pick it up.

It answers *area*, not frequency. Two things make it work locally:

- yosys' own frontend has no package support and no `inside` operator, so the
  script copies `code/` to a temporary tree and applies two semantically
  identical shims (`import frontend_pkg::*` becomes localparams; `x inside {a,b}`
  becomes `(x == a) || (x == b)`). The RTL in the repository is untouched.
- `sta` in yosys 0.71 takes no options and reports no paths, and OpenSTA has no
  Homebrew formula, so there is **no fmax** from this path.

Measured this way (full design, 256-word memory, stage 6):

| stage | feature added | area (um^2) |
|---|---|---|
| 3 | early resolution | 648,887 |
| 4 | load-use forwarding | 659,957 |
| 5 | jalr in decode | 657,828 |
| 6 | return-address stack | 675,540 |

Frequency still needs `fmax_sweep.sh` on an EA machine, which fills the same
CSV with an fmax column.

## Timing on a laptop: Yosys + OpenSTA in Docker

`synthesis/local_synth.sh <stage>` does area and timing in one run: yosys builds
the netlist, OpenSTA in a container times it, and the row lands in
`synthesis/fmax.csv`, which `stage_sweep.py --synth` reads and prints beside the
cycle counts.

`sta` in yosys 0.71 is a stub (no options, no paths), which is why timing needs
the container. This runs the repository's own `timing.tcl` against a netlist
produced by `local_synth.sh`:

```bash
brew install yosys
./synthesis/local_synth.sh 6          # writes area; the netlist step is below
# build synth.v with the shim flow, then:
export PERIOD=10 NETLIST=synth.v
docker pull --platform linux/amd64 openroad/opensta:latest
docker run --rm --platform linux/amd64 -v "$PWD":/work -w /work \
  -e PERIOD -e NETLIST --entrypoint /OpenSTA/build/sta \
  openroad/opensta:latest -exit synthesis/timing.tcl
```

It prints `RESULT worst_slack_ns` / `period_min_ns` / `fmax_mhz` plus the full
`report_checks` path, including start and end points.

### Read the number with suspicion

Measured this way the design reports 17.8 MHz (stage 6, memory included) and
25.5 MHz (stage 5), but the worst path starts with a **34 ns clock-to-Q on one
flop** followed by a **10 ns single gate**. Neither exists in sky130; both are
fanout/load artifacts, because yosys does not buffer for fanout and OpenSTA has
no wire-load model here. The path *structure* is meaningful -- it is the
PC-to-PC redirect loop, through the instruction-memory mux tree -- but the
magnitude, and therefore any comparison between stages, is not.

For a frequency you can quote, use librelane (OpenROAD) on an EA machine: it
buffers, applies wire loads, and produces a number that means something.

Area is not affected by that problem and is reported normally.

## Fresh clone: what works with which tools

The EDA tools are not vendored, so what a script can do depends on the machine:

| installed | what you get |
|---|---|
| verilator + python3 | the full 69-test suite, cycles, CPI, overhead, geomean speedup -- the actual measurements |
| + `brew install yosys` | area per stage |
| + Docker Desktop and `docker pull --platform linux/amd64 openroad/opensta` | fmax and the path report |

```bash
# minimum, no EDA tools at all
make sim-all -C verif/
python3 code/benchmarks/compare_suites.py

# everything, including synthesis
python3 code/benchmarks/stage_sweep.py --stages 4 5 6 --synth
```

`synthesis/fmax.csv` is intentionally gitignored: it is a measurement of one
commit, and shipping it would let a stale number travel with the code. Without
it, the area and fmax columns print `--` and the script says why rather than
inventing a value. `local_synth.sh` checks for yosys up front and exits with the
install command if it is missing.
