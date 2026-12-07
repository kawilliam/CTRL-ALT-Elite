# Branch and RAS tests

Eight C programs, compiled with `riscv64-elf-gcc -O2`, covering what the branch
and return-stack features do. They share a folder because they share a
mechanism: the predictor and the return stack both live in fetch, and the two
sets are measured against the same build.
Rebuild with `make bench-build`.

| test | what it is | why |
|---|---|---|
| `predictable_loop.c` | one back-edge, taken 39 times then not taken once | a predictor should win here, because the pattern repeats |
| `alternating.c` | branch changes direction every iteration | a 2-bit counter never settles, so this is where a *cheaper* mispredict pays |
| `many_branches.c` | four conditional branches per iteration | exercises the table, not the ability to follow one loop |
| `no_branches.c` | straight-line arithmetic | worst case: nothing to predict |

Measured with and without the predictor, with all three bypass paths present on
both sides, so the only difference is prediction:

| test | without | with | change | squashes |
|---|---|---|---|---|
| predictable_loop | 377 | 305 | −19.1% | 40 → 3 |
| alternating | 416 | 344 | −17.3% | 60 → 23 |
| many_branches | 406 | 354 | −12.8% | 30 → 3 |
| no_branches | 49 | 49 | 0.0% | 1 → 0 |

Prediction is worth the most where the pattern repeats, and the flush count
collapses from 131 to 29 across the four tests. The worst case does not move,
which is the point of including it.

## Return-address stack

Four C programs, compiled with `riscv64-elf-gcc -O2`, that isolate what the
return-address stack does. Rebuild with `make bench-build`.

| test | what it is | why |
|---|---|---|
| `single_call_site.c` | 20 calls from one site | the BTB already predicts that return, so the stack should add little |
| `two_call_sites.c` | one callee reached from two callers | its single return instruction now has two targets, which one BTB entry cannot hold |
| `nested_calls.c` | the same callee called directly and through a wrapper | nesting with a shared callee, again two targets for one return |
| `no_calls.c` | a loop with no calls | worst case: nothing to push |

Measured with the stack disabled on one side (`NO_RAS=1`) against the same build,
so prediction is present in both:

| test | s4 no RAS | s4 RAS | change |
|---|---|---|---|
| single_call_site | 246 | 245 | −0.4% |
| two_call_sites | 458 | 436 | −4.8% |
| nested_calls | 250 | 235 | −6.0% |
| no_calls | 232 | 232 | 0.0% |

Two notes on writing these in C. gcc merges identical calls in one loop into a
single `jal`, so the two-site case routes through two different *callers*; and
the callee reads a `volatile` so it is neither inlined nor constant-folded.
Without both, the program compiles to a single call site and the test proves
nothing.
