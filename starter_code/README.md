# EECS-4201-project

This is the starter code for YorkU's EECS 4201 course project that progressively builds a fully-pipelined 5-staged in-order RISC-V core that supports the RV32I instruction set.
SystemVerilog is the hardware descriptive language (HDL) used to implement the core.

## Project structure
Four directories carry the project: `code` (the design), `verif` (the harness),
`synthesis` (the flow and its library) and `scripts` (everything you run).
The `code` directory houses the main hardware logic design, the `verif` holds the build scripts and sample tests to verify and simulate your design, and the `synthesis` holds the synthesis scripts and cell library.

## Code structure
The following files are present in the `code` directory:
- `rv_core.sv`: This is the top level design that instantiates all the logic modules. The top level design is called `rv_core`
- `fetch.sv`: Implements the fetch stage logic
- `decode.sv`: Implements the decode stage logic
- `igen.sv`: Implements the immediate value generator logic
- `control.sv`: Implements the control path.
- `branch_control.sv`: Implements the branching control path
- `alu.sv`: Implements the execute stage (ALU implementation)
- `memory.sv`: Top level memory stage that instantiates `memory_controller` and `main_memory`
- `memory_controller.sv`: Implements the memory controller logic that interfaces with the main memory
- `main_memory.sv`: Implements the memory module
- `register_file.sv`: Implements the register file data path component
- `writeback.sv`: Implements the writeback stage
- `stall_flush_logic.sv`: Implements the stall and flush logic

## Quick start

Everything this project reports is produced by a script; nothing is typed by
hand. From `starter_code/`:

```bash
make install     # install what is missing (brew formulas, toolchain, OpenSTA image)
make tools       # what is installed, and what each missing tool disables
make test        # the 75-test suite (needs verilator)
make measure     # cycles, CPI, overhead, geomean speedup per suite
make stats       # every statistic in one report
make feature FEATURE=branch   # one feature, measured across the rung it spans
make synth STAGE=2            # sky130 area for one configuration
make stages      # the four configurations in one table: cycles, CPI, area
make everything  # all of the above, instructor suite included
```

`make tools` is the right first command on a fresh clone: it names each missing
tool and the command that installs it, and says which numbers you lose without
it. The cycle counts need only verilator; area needs yosys; fmax needs Docker
with the `openroad/opensta` image. Missing tools leave `--` in the tables rather
than a made-up value.

The core can be rebuilt at any point in its history with one parameter:

```bash
make run -C verif/ TEST_DIR=benchmarks/grader_tests TEST=Fibonacci STAGE=2
```

Each rung is named for what it adds:

| stage | what it adds |
|---|---|
| baseline (0) | 5-stage pipeline |
| predictor + RAS (1) | pre-decoder, BHT, BTB, speculative return stack |
| early resolution + load fix (2) | branches and jalr resolve in decode; load forwarding with the narrow interlock |
| macro-op fusion (3) | addi+branch pairs fused in fetch (demonstration only) |

## Command reference

Everything runs from `starter_code/`. `make tools` prints the same list filtered
by what is actually installed, and says which numbers each missing tool costs.

| command | what it does |
|---|---|
| `make tools` | what is installed, and what each missing tool disables |
| `make install` | install anything missing (brew formulas, toolchain, OpenSTA image) |
| `make test` | the 75-test suite |
| `make measure` | run the suite, then cycles, CPI, overhead and geomean per suite |
| `make stats` | every statistic in one report: cycles, per-stage ladder, static census |
| `make stats --fmax` | the same, with fmax and MIPS (EA-machine numbers only) |
| `make feature FEATURE=branch` | one feature across the rung it spans: `predict`, `ras`, `resolution`, `fusion`, `macroop` |
| `make synth STAGE=2` | sky130 area for one configuration |
| `make stages STAGES="1 2 3"` | the configuration ladder in one table |
| `make everything` | test, measure and the full ladder |
| `make bench-build -C verif/` | rebuild every benchmark image from its source |
| `make clean` | remove build outputs |

Single tests and folders go through the harness directly:

| command | what it does |
|---|---|
| `make run -C verif/ TEST_DIR=benchmarks/branch_tests TEST=alternating STAGE=0` | one test at one configuration; prints cycles, stalls, squashes, CPI |
| `make run-all -C verif/ TEST_DIR=benchmarks/grader_tests` | every test in one folder |
| `make sim-all -C verif/` | every test in every folder |
| `make tb-ras_tb -C verif/` | one unit testbench (`tb-fuse_detect_tb`, `tb-pre_decode_tb` likewise) |

The scripts behind them take the same arguments and print more:

| script | what it does |
|---|---|
| `python3 scripts/stats.py cycles` | per-test cycles, CPI, stalls, grouped by folder |
| `python3 scripts/stats.py stages --stages 0 1 2 3` | the ladder, per suite |
| `python3 scripts/feature.py branch` | one feature, both sides, with flush counts |
| `python3 scripts/objdump_analysis.py file.objdump` | what is in a compiled binary |
| `python3 scripts/build_kernels.sh` | assemble/compile the benchmark images |
| `scripts/synth_local.sh 2` | area (and structural timing) on a laptop |
| `scripts/synth_ea_all.sh` | area and fmax for every configuration on an EA machine |
| `scripts/fmax_pnr.sh` | place, buffer and time, for a frequency worth quoting |
| `scripts/tools.sh --install` | same as `make install` |
| `scripts/check_eol.sh` | files whose line endings differ from main |

`STAGE` is the configuration: 0 baseline, 1 predictor and return stack, 2 early
resolution and the load fix (the default), 3 macro-op fusion.

## Synthesis
You will synthesis your design using a 130nm library provided by Skywater + Google. To run the synthesis, in a terminal on the EA machine, invoke the librelane suite of EDA tools by executing `librelane`. This will open a nix-shell. After that invoke `yosys synthesis/synthesis.ys`. yosys will run a series of hardware optimizations and do a technology mapping against the 130nm library and generate a report. 

## Getting started
Note that the below steps assume a linux environment with ModelSim or Verilator installed.

### Step 0: Setup your workstation
You will need a workstation (duh) to do the project. You may either use your personal computer or use one of the linux remote machines [EA machines](https://remotelab.eecs.yorku.ca/#/) provided by the department. We will use  [Verilator](https://verilator.org/) to build and simulate the design and use [gtkwave](https://gtkwave.sourceforge.net/) to view the VCD waveforms. Both of these are available on the EA machines.

The below steps have been tested on a EA linux machine provided by the department and on a personal linux workstation. If you would like to develop on a windows system, then you will have to develop your own scripts and methodologies to load and test your designs.

### Step 1: Get the starter code
------------------------------------

### Step 2: Check your environment
------------------------------------

Open a terminal and execute the following:
- `verilator --version` : This should return a string displaying the verilator version
- `gtkwave --version`: This should return a string displaying the gtkwave version

### Step 3: Compiling the code
------------------------------------
- In the current directory, invoke the following command to build your hardware model using verilator: `make compile-tb -C verif/`.
  This will compile your hardware design and output any syntax or hardware design bugs. Pay close attention to the errors.
  I recommend to use `make compile-tb WARN=1 -C verif/` and pay close attention to the warnings.

- Once the design is compiled, you can invoke the following command to run the sample testbench using `make tb-template_tb -C verif/`
- You can also run your design on a test benchmark by invoking the following command: `make run -C verif/ TEST_DIR=test-bmarks TEST=test1`.
  If you want to run all the benchmarks in a directory, do not include the `TEST` command line argument

## Step 4: Testing the code
------------------------------------
- You **must** write your own testbenches (TB) to test your design. A sample TB is available for you to extend in `verif/template_tb.sv`.
- I strongly suggest first checking your logic using custom TBs and corresponding waveforms using gtkwave and then running the sample benchmarks in `verif/tests`
- On running a benchmark in `verif/tests`, one of three outputs are possible:
     - `Test Passed`: Your design successfully passed the test
     - `Test Failed`: Your design failed the test
     - `Simulation TIMEOUT`: Your test took a long time to execute on the hardware

- For the `Test Failed` and `Simulation TIMEOUT` cases, you can open the waveforms located in the `Sim` directory using `gtkwave Sim/<name of .vcd file>`.

### Step 5: Submitting code to eclass
------------------------------------
- After you have verified your design, zip up the `code/` directory and submit on eclass.

### Acknowledgements
------------------------------------
Many thanks to the Fall 2025 students of EECS 4201 who caught bugs and suggested improvements to this project (Hussein, Salwan, Abdulbasit, Minhyeok, Areeba, Nitant, Anthony, Vikram, Steven, Cheuk, Clarence, Patrick, Dylan, Aadi, Paavan, Harman, Arnav, Salim, Salman, Manya, Artin, Yousif, Anagha, Kiet, Colin, Kaibin, Jackie, Quardin, Mavra, Kosy, Kanwarpartap, Paramkumar, Mateo, Taha, Sara, Abdullah, Ariana, and Erwin).

