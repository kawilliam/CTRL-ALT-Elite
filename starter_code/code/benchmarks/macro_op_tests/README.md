# Macro-op tests

Four C programs written to exercise the `addi`+branch pattern that macro-op
fusion looked for. **There is no fusion in the core** — it was measured and
rejected (see the project report) — so these cannot show a runtime improvement.
What they document is the finding itself.

| test | written as |
|---|---|
| `canonical_loop.c` | counter decremented by `addi`, branch tests that same register |
| `two_pairs.c` | two such loops back to back |
| `mirrored_loop.c` | the counter appears in the branch's second operand |
| `no_pair_loop.c` | the decrement happens first, so the branch is preceded by other work |

Measured with `objdump_analysis.py` on the compiled binaries: **zero
`addi`+branch adjacencies in all four**, including the two written in the
canonical form.

That is not a mistake in the tests. At `-O2` gcc schedules the loop body
between the counter decrement and the branch:

```
1000028:  addi  a5, a5, -1     <- the decrement
100002c:  add  a4, a4, a3      <- the body, scheduled in between
1000030:  bnez  a5, loop       <- the branch
```

Which is the same reason fusion did not transfer: hand-written loops present
the pair, compiled code does not. These four tests are the small, readable
demonstration of that, and they are what the fusion census in the report refers
to.
