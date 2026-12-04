# Synthesis scripts

One script, `synthesis.ys`, which reads the real `code/main_memory.sv`. It
writes `synth.v` and `synth.json`; `fmax_sweep.sh` runs it for a chosen stage and
sweeps the clock period with OpenSTA.

`STAGE=<n>` selects the core configuration (see `CORE_STAGE` in `code/rv_core.sv`).

## The memory is part of the design

`code/main_memory.sv` is a behavioural array written for simulation. Synthesised
as-is it becomes a mux tree whose read path is a large share of both area and the
critical path. That is not an artefact to be designed around: the memory is part
of the core, so its cost belongs in the number. An earlier version of this flow
blackboxed it to measure "the pipeline only"; that path is gone, because a
frequency for a core without its memory is not a frequency anyone can use.

Measured with the memory included (stage 4): 675,540 um^2, of which 292,564 is
the rest of the core -- the array is 57% of the design.

## Area on a laptop, without librelane

`scripts/synth_local.sh [stage]` maps the design against the sky130
library with a plain `brew install yosys`, and records the area in
`synthesis/fmax.csv` where the analysis scripts pick it up.

It answers *area*, not frequency. Two things make it work locally:

- yosys' own frontend has no package support and no `inside` operator, so the
  script copies `code/` to a temporary tree and applies two semantically
  identical shims (`import frontend_pkg::*` becomes localparams; `x inside {a,b}`
  becomes `(x == a) || (x == b)`). The RTL in the repository is untouched.
- `sta` in yosys 0.71 takes no options and reports no paths, and OpenSTA has no
  Homebrew formula, so there is **no fmax** from this path.

Measured this way (full design, 256-word memory, stage 4):

| stage | feature added | area (um^2) |
|---|---|---|
| 3 | early resolution | 648,887 |
| 4 | load-use forwarding | 659,957 |
| 5 | jalr in decode | 657,828 |
| 6 | return-address stack | 675,540 |

Frequency still needs `fmax_sweep.sh` on an EA machine, which fills the same
CSV with an fmax column.

## Timing on a laptop: Yosys + OpenSTA in Docker

`scripts/synth_local.sh <stage>` does area and timing in one run: yosys builds
the netlist, OpenSTA in a container times it, and the row lands in
`synthesis/fmax.csv`, which `stage_sweep.py --synth` reads and prints beside the
cycle counts.

`sta` in yosys 0.71 is a stub (no options, no paths), which is why timing needs
the container. This runs the repository's own `timing.tcl` against a netlist
produced by `local_synth.sh`:

```bash
brew install yosys
./scripts/synth_local.sh 6          # writes area; the netlist step is below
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

Measured this way the design reports 17.8 MHz (stage 4, memory included) and
25.5 MHz (stage 4), but the worst path starts with a **34 ns clock-to-Q on one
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
make test
python3 scripts/stats.py cycles

# everything, including synthesis
python3 scripts/stats.py stages --synth
```

`synthesis/fmax.csv` is intentionally gitignored: it is a measurement of one
commit, and shipping it would let a stale number travel with the code. Without
it, the area and fmax columns print `--` and the script says why rather than
inventing a value. `local_synth.sh` checks for yosys up front and exits with the
install command if it is missing.

## Real frequency

The synthesis-only flow above cannot measure frequency: OpenSTA reads a mapped
netlist with no placement, no wire capacitance and no buffers, so every net looks
like an infinite load. The giveaway is a flip-flop reporting tens of nanoseconds
of clock-to-Q -- physically impossible, and it means the number describes fanout,
not logic.

Two ways to get one that means something, both on an EA machine:

```bash
./scripts/fmax_pnr.sh           # place, buffer, time -- minutes per config
librelane synthesis/librelane/config.yaml   # full P&R, tens of minutes
```

`fmax_pnr.sh` runs `synthesis/openroad/place_sta.tcl`: floorplan, place,
`estimate_parasitics -placement`, `repair_design` (which inserts the buffers
whose absence inflated the path), then STA. It writes
`synthesis/fmax_pnr.csv`, kept separate from `fmax.csv` so the two methods can
never be confused in a table.

The librelane config routes, adds a clock tree and extracts real parasitics --
that is the signoff number. The place-and-time path is an estimate: good for
comparing configurations against each other, not for quoting as silicon.
