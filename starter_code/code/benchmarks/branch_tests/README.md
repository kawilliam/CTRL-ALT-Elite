# Branch tests

Four C programs, compiled with `riscv64-elf-gcc -O2`, that isolate what the
branch features do. Rebuild with `make bench-build`.

| test | what it is | why |
|---|---|---|
| `predictable_loop.c` | one back-edge, taken 39 times then not taken once | a predictor should win here, because the pattern repeats |
| `alternating.c` | branch changes direction every iteration | a 2-bit counter never settles, so this is where a *cheaper* mispredict pays |
| `many_branches.c` | four conditional branches per iteration | exercises the table, not the ability to follow one loop |
| `no_branches.c` | straight-line arithmetic | worst case: nothing to predict |

Measured cycles across the ladder (`--stages 2 3 4`):

| test | pre-decoder (2) | branch prediction (3) | early resolution (4) |
|---|---|---|---|
| predictable_loop | 377 | 305 | 302 |
| alternating | 376 | 344 | 321 |
| many_branches | 406 | 354 | 351 |
| no_branches | 49 | 49 | 49 |

Prediction is worth the most on `predictable_loop` (19%); early resolution is
worth the most on `alternating` (7%), exactly as the mechanism predicts. The
worst case does not move at all, which is the point of including it.
