# Instructor-provided benchmarks

**Source: the EECS 4201 course benchmark set, distributed by the instructor
(December 2026). Not written by this project.** Copied here unmodified so that
the local suite can be compared against the programs that are actually graded.

Ten programs, each in six forms:

| extension | what it is |
|---|---|
| `.c` | the C source |
| `.s` | the compiled RV32I assembly |
| `.x` | one 32-bit hex word per line — the memory image this project's testbench loads |
| `.bin` / `.raw` / `.elf` | alternative binary forms, not used by the testbench |

`gcd`, `fact-short`, `BubbleSort`, `CheckVowel`, `Fibonacci`, `SimpleAdd`,
`SimpleIf`, `SumArray`, `Swap`, `SwapShift`.

## Why they matter

Everything else under `code/benchmarks/` was written for this project, and two
experiments showed that hand-written kernels mispredict the graded effect in both
directions: fusion looked 50x better locally than it graded, and the load-use fix
looked 1.3x worse. These ten are the real workloads, so a cycle count from them
is the closest local proxy to the autograder that exists.

## Running them

```bash
make run -C verif/ TEST_DIR=benchmarks/professor TEST=gcd
```

The `.objdmp` files can be analysed directly:

```bash
python3 code/benchmarks/objdump_analysis.py code/benchmarks/professor/BubbleSort.objdmp
```

## Caveat

These are the graded programs. A number measured here describes the course's
workload, not this project's own kernels — quote the two separately.
