# Macro-op tests

Four C programs written to exercise the `addi`+branch pattern that macro-op
fusion looked for. **There is no fusion in the core** — it was measured and
rejected — so these cannot show a runtime improvement. What they document is why.

| test | written as | what the compiler produced |
|---|---|---|
| `canonical_loop.c` | counter decremented by `addi`, branch tests that register | 1 pair, 22 instructions |
| `two_pairs.c` | two such loops back to back | 1 pair, 29 instructions |
| `mirrored_loop.c` | counter in the branch's second operand | 1 pair, 26 instructions |
| `no_pair_loop.c` | decrement first, other work between it and the branch | 1 pair, 24 instructions |

Measured with `scripts/stats.py static`. Two things follow, and both matter:

**The source shape does not decide the pattern.** `no_pair_loop.c` was written so
that no `addi` sits next to a branch, and the compiler produced a pair anyway by
scheduling differently than the source implies. Writing loops to be fusion
friendly, in C, is not something a programmer controls.

**One pair is worth about 4%** of the instructions in that loop and less overall,
because the pair sits in one place in the code. Our hand-written kernels showed
25.6% of dynamic instructions in fusable pairs; compiled code shows this. That
gap — 4% here against 25.6% there — is the reason the fusion experiment did not
transfer, and the reason it was dropped rather than tuned.

Rebuild with `make bench-build -C verif/`.
