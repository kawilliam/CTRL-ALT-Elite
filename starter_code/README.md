# EECS-4201-project

This is the starter code for YorkU's EECS 4201 course project that progressively builds a fully-pipelined 5-staged in-order RISC-V core that supports the RV32I instruction set.
SystemVerilog is the hardware descriptive language (HDL) used to implement the core.

## Project structure

Two directories carry the core: `code` is the design and its testbenches,
`verif` is the harness that builds and runs it. `code/benchmarks/` holds the
programs: the ten graded ones from the course, and two folders written here.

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

## Running it

From `starter_code/`:

```bash
make test                     # the 75-test suite (needs verilator)
make run -C verif/ TEST_DIR=benchmarks/grader_tests TEST=Fibonacci
make tb-ras_tb -C verif/      # one unit testbench
make clean                    # remove build outputs
```

`make test` runs every program under `verif/tests/`: the 38 RISC-V instruction
tests, 13 directed pipeline tests, 2 sample benchmarks and the 10 graded ones in
`code/benchmarks/grader_tests/`. `make run` runs one of them and prints cycles, stalls,
squashes and CPI.

Adding `+trace` to the simulation binary prints one line per cycle -- fetch PC,
retired word, redirects and stalls -- which is what the demonstration uses.
### What the demo shows

`code/benchmarks/grader_tests/` holds the ten graded programs. `make run` prints
cycles, stalls, squashes and CPI for one of them, and `+trace` prints a line per
cycle. The five-stage pipeline and its hazard handling are the demonstration.

Synthesis and the area numbers are not part of this repository: they were
produced separately on an EA machine and are reported in the project report.
