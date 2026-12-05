#!/usr/bin/env python3
"""Measure one feature by running exactly the stages that differ by it.

  python3 scripts/feature.py predict      baseline (0) -> predictor + RAS (1)
  python3 scripts/feature.py ras          the four call tests, same two stages
  python3 scripts/feature.py resolution   1 -> 2, early resolution + load fix
  python3 scripts/feature.py fusion       2 -> 3, macro-op fusion
  python3 scripts/feature.py all          every feature, in ladder order

Each feature is one rung of CORE_STAGE, so the measurement is the two builds
either side of that rung and nothing else. Prints cycles per test, the difference,
and a total; the worst-case test in each set should show no change, which is the
check that the difference is the feature and not the build.
"""
import argparse
import subprocess
import sys
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERIF = os.path.join(REPO, "verif")
BENCH = os.path.join(REPO, "code", "benchmarks")

# feature -> (folder, stage without, stage with, tests or None for all)
# feature -> (folder, rung without, rung with, tests or None, extra make vars per side)
# "branch" uses the stage-4 rubric's baseline: all three bypass paths enabled,
# which rung 0 does not have on its own.
FEATURES = {
    "branch":     ("branch_tests", 0, 1,
                   ["predictable_loop", "alternating", "many_branches", "no_branches"],
                   {"LOAD_FWD": 1}, {"LOAD_FWD": 1}),
    # the stack lives inside rung 1 with prediction, so it is isolated by
    # disabling only the stack on one side rather than by changing the rung
    "ras":        ("branch_tests", 1, 1,
                   ["single_call_site", "two_call_sites", "nested_calls", "no_calls"],
                   {"LOAD_FWD": 1, "NO_RAS": 1}, {"LOAD_FWD": 1}),
    # fusion is compared against rung 2, which already carries all three bypass
    # paths, so the rubric baseline is the lower rung here.
    "macroop":    ("macro_op_tests", 2, 3, None, {}, {}),
    "resolution": ("grader_tests", 1, 2, None, {}, {}),
    "fusion":     ("macro_op_tests", 2, 3, None, {}, {}),
}
NOTES = {
    "ras": "rung 1 with and without the stack (NO_RAS); prediction is present on both sides",
    "fusion": "the detector is instantiated only from rung 3; rung 2 is without it",
    "macroop": "same measurement as fusion, on the suite written for the pattern",
}


def run_one(stage, folder, test, extra=None):
    """Cycles, stalls, squashes, CPI for one test at one rung."""
    cmd = ["make", "run", "-C", VERIF, "TEST_DIR=benchmarks/" + folder,
           "TEST=" + test, "STAGE=" + str(stage)]
    for k, v in (extra or {}).items():
        cmd.append(f"{k}={v}")
    for attempt in (1, 2):
        out = subprocess.run(cmd, capture_output=True, text=True).stdout
        seen = {}
        for line in out.splitlines():
            for key, name in (("Total Cycles", "cycles"), ("Stalls", "stalls"),
                              ("Squashes", "squashes"), ("Final CPI", "cpi")):
                if line.startswith(key):
                    try:
                        seen[name] = float(line.split(":")[1].strip())
                    except (IndexError, ValueError):
                        pass
        if "cycles" in seen:
            return seen
    return None


def tests_for(folder, wanted):
    if wanted:
        return wanted
    names = []
    for f in sorted(os.listdir(os.path.join(BENCH, folder))):
        if f.endswith(".x"):
            names.append(f[:-2])
    return names


def run(name):
    folder, lo, hi, wanted, extra_lo, extra_hi = FEATURES[name]
    tests = tests_for(folder, wanted)
    print(f"\n{name}: {folder}, rung {lo} -> {hi}")
    if notes := NOTES.get(name):
        print(f"  note: {notes}")
    print(f"  {'test':20}{'cycles':>14}{'stalls':>12}{'squashes':>12}{'CPI':>12}")
    print(f"  {'':20}{str(lo):>6}{str(hi):>8}{str(lo):>5}{str(hi):>7}"
          f"{str(lo):>6}{str(hi):>6}{str(lo):>6}{str(hi):>6}")
    tot = {k: [0.0, 0.0] for k in ("cycles", "stalls", "squashes")}
    for t in tests:
        a = run_one(lo, folder, t, extra_lo)
        b = run_one(hi, folder, t, extra_hi)
        if a is None or b is None:
            print(f"  {t:20}{'failed':>46}")
            continue
        for k in tot:
            tot[k][0] += a[k]
            tot[k][1] += b[k]
        d = b["cycles"] - a["cycles"]
        pct = 100.0 * d / a["cycles"] if a["cycles"] else 0.0
        print(f"  {t:20}{a['cycles']:6.0f}{b['cycles']:8.0f}{d:+5.0f}{pct:+5.1f}%"
              f"{a['stalls']:5.0f}{b['stalls']:7.0f}"
              f"{a['squashes']:6.0f}{b['squashes']:6.0f}"
              f"{a['cpi']:6.2f}{b['cpi']:6.2f}")
    if tot["cycles"][0]:
        a, b = tot["cycles"]
        print(f"  {'TOTAL':20}{a:6.0f}{b:8.0f}{b - a:+5.0f}{100.0*(b-a)/a:+5.1f}%"
              f"{tot['stalls'][0]:5.0f}{tot['stalls'][1]:7.0f}"
              f"{tot['squashes'][0]:6.0f}{tot['squashes'][1]:6.0f}")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("feature", choices=list(FEATURES) + ["all"])
    args = ap.parse_args()
    names = list(FEATURES) if args.feature == "all" else [args.feature]
    for n in names:
        run(n)


if __name__ == "__main__":
    main()
