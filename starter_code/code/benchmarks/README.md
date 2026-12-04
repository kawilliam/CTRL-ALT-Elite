# Benchmarks

Four folders, each with its own README explaining why its tests are shaped the
way they are.

| folder | contents | how it is measured |
|---|---|---|
| `grader_tests/` | the ten graded programs, provided by the instructor, with C source, assembly and disassembly | `scripts/stage_sweep.py` |
| `branch_tests/` | four tests for the branch features: three that improve, one with no branches | pre-decoder (2) → early resolution (4) |
| `ras_tests/` | four tests for the return-address stack: three that improve, one with no calls | early resolution (4) → return-address stack (5) |
| `macro_op_tests/` | four tests written for the fusion pattern; they show why fusion was rejected | `scripts/stats.py static` |

## Building

```bash
make bench-build -C verif/          # every test folder
scripts/build_kernels.sh ras_tests/*.c   # one folder or one file
```

C tests are compiled with `riscv64-elf-gcc -O2`, freestanding, entry at
`BASE_ADDR`, linked by `link.ld`. They include `feature_test.h`, whose `report()`
sets `x1` for pass/fail and issues the closing `ecall`.

Twelve of these tests are ordinary C on purpose. Three things in that route cost
a rewrite each, and are worth knowing before adding a test:

- gcc inlines and constant-folds small callees, so a "call" test can compile to
  no calls at all. `noinline` plus a `volatile` return keeps them.
- gcc merges identical calls in one loop into a single `jal`, so two "call
  sites" become one. Route them through different callers instead.
- a `volatile` loop bound forces a reload before the branch, which destroys the
  `addi`+branch adjacency a macro-op test is trying to show. Read the bound once
  into a local.

`grader_tests/*.c` are not built here: the instructor's sources use a header
that was not distributed, and their images ship with the set.

## Running

```bash
make run -C verif/ TEST_DIR=benchmarks/ras_tests TEST=two_call_sites STAGE=6
make run-all -C verif/ TEST_DIR=benchmarks/ras_tests
```

`STAGE=0..5` selects the core configuration; see `CORE_STAGE` in
`code/rv_core.sv`. Stage 6 is the default.
