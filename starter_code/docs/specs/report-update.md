# Spec: report additions for the feature ladder

Purpose: bring `project-report.tex` into agreement with the shipped core. The
report predates the configurable build and describes experiments run in sequence
rather than the design that resulted.

Scope: how the code works, what each feature does mechanically, and what the
tests and measurements showed. Build tooling, assemblers and compiler behaviour
are out of scope.

## Sections and lengths

1. `Implementation` (≈420 words). Purpose: describe the core as one pipeline with
   seven feature blocks, so a reader can find each in the source. Key terms:
   feature mask, generate block, speculative push, pointer checkpoint, fused
   pair, shape selection.
   Content order: the five stages and the control problem; the feature masks and
   why disabled features produce no logic; then each block in pipeline order --
   pre-decoder, predictor, return stack, resolve-in-decode, load forwarding,
   fusion -- one sentence of mechanism each.
   No results here; this section is only what the code does.

2. `The feature ladder` (≈380 words). Purpose: the four configurations and their
   measured cost. Table: cycles, CPI, area. One paragraph on why fusion must sit
   after decode-stage resolution, one on the two fusion shapes.

3. `Feature tests and results` (≈330 words). Purpose: what each test set
   isolates and what it produced. Content: branch tests (prediction versus early
   resolution, which test gains from which), return-stack tests (one site,
   two targets, nesting, no calls), fusion tests (one pair per program, 4% of
   instructions), worst cases unchanged in every set.

4. `Why no frequency is quoted` (≈200 words). Keep as is: a measurement result,
   with the 93.93 ns arc as evidence.

5. Future work (≈90 words). RAS shipped; the memory array is the limit.

## Constraints

- Third person, present tense for what exists, past for what was measured.
- No first person, no change log, no reference to this spec, no tooling trivia.
- Each figure appears once; the ladder table is the only per-configuration list
  of cycles.
- Every claim carries a number or a mechanism; anything that cannot is cut.
- LaTeX: reuse the existing table style, no new packages.
