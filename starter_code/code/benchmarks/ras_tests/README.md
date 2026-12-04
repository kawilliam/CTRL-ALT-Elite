# RAS tests

Four C programs, compiled with `riscv64-elf-gcc -O2`, that isolate what the
return-address stack does. Rebuild with `make bench-build`.

| test | what it is | why |
|---|---|---|
| `single_call_site.c` | 20 calls from one site | the BTB already predicts that return, so the stack should add little |
| `two_call_sites.c` | one callee reached from two callers | its single return instruction now has two targets, which one BTB entry cannot hold |
| `nested_calls.c` | the same callee called directly and through a wrapper | nesting with a shared callee, again two targets for one return |
| `no_calls.c` | a loop with no calls | worst case: nothing to push |

Measured cycles (`--stages 3 4`):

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
