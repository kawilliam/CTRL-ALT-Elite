#!/usr/bin/env python3
"""Build every stage of the core and measure the same suites on each.

The core has a CORE_STAGE parameter (code/rv_core.sv) that rebuilds it at any
point in its history:

    0 bare pipeline          3 + early resolution
    1 + pre-decoder          4 + load-use forwarding
    2 + BHT/BTB              5 + jalr in decode (shipped)

This script runs each stage against the two suites that matter -- our kernels
and the instructor's graded programs -- and prints cycles and CPI per stage, so
the effect of each feature on the *graded* workload is visible in one table
rather than inferred from our own kernels.

Usage:
    python3 code/benchmarks/stage_sweep.py                 # all stages, both suites
    python3 code/benchmarks/stage_sweep.py --stages 3 4 5
    python3 code/benchmarks/stage_sweep.py --suite kernels # our kernels only
    python3 code/benchmarks/stage_sweep.py --keep-going    # don't stop on failure

Each run prints one line per test as it goes; the table is printed at the end.
"""

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
VERIF = os.path.join(REPO, "verif")

CYCLE_RE = re.compile(r"Total Cycles\s*:\s*(\d+)")
PASS_RE = re.compile(r"Test Passed")


def discover(directory, prefix_dir):
    """Test names from the .x images in a benchmark directory."""
    if not os.path.isdir(directory):
        return []
    names = sorted(f[:-2] for f in os.listdir(directory) if f.endswith(".x"))
    return [(n, prefix_dir) for n in names]


def rebuild(stage):
    """Force a fresh model for this stage.

    Changing CORE_STAGE only changes a Verilator -G flag, and make does not see
    that as a reason to rebuild, so without this every stage would silently be
    measured with whichever binary was built last. Deleting the object
    directories makes the first test of the stage rebuild.
    """
    for d in glob.glob(os.path.join(VERIF, "obj_dir_*")):
        shutil.rmtree(d, ignore_errors=True)


def run_one(stage, name, test_dir):
    """Run one test at one stage. Returns (cycles, passed)."""
    cmd = ["make", "run", "-C", VERIF, "TEST_DIR=" + test_dir, "TEST=" + name,
           "STAGE=" + str(stage)]
    out = subprocess.run(cmd, capture_output=True, text=True).stdout
    m = CYCLE_RE.search(out)
    cycles = int(m.group(1)) if m else None
    return cycles, bool(PASS_RE.search(out))


def measure(stage, suite, keep_going):
    total_c = total_i = 0
    passed = failed = 0
    missing = 0
    for name, test_dir in suite:
        cycles, ok = run_one(stage, name, test_dir)
        if cycles is None:
            missing += 1
            status = "FAIL" if not keep_going else "no-result"
            print(f"    {name:18} {status}")
            if not keep_going:
                return None
            continue
        # instruction count is not printed by every testbench; cycles alone
        # are enough for the table, and each row records pass/fail.
        if ok:
            passed += 1
            total_c += cycles
        else:
            failed += 1
        print(f"    {name:18} {cycles:6d} cyc  {'pass' if ok else 'FAIL'}")
    return {"cycles": total_c, "passed": passed, "failed": failed,
            "missing": missing, "n": passed + failed}


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--stages", nargs="+", type=int, default=[0, 1, 2, 3, 4, 5])
    ap.add_argument("--suite", choices=["both", "kernels", "instructor"],
                    default="both")
    ap.add_argument("--keep-going", action="store_true",
                    help="continue past a test that does not produce a result")
    args = ap.parse_args()

    suites = {}
    if args.suite in ("both", "kernels"):
        suites["kernels"] = discover(HERE, "benchmarks")
    if args.suite in ("both", "instructor"):
        suites["instructor"] = discover(os.path.join(HERE, "professor"),
                                        "benchmarks/professor")
    for name, s in suites.items():
        if not s:
            sys.exit(f"no .x images found for suite '{name}'")

    results = {}
    for stage in args.stages:
        print(f"\n=== STAGE {stage} ===")
        rebuild(stage)
        results[stage] = {}
        for label, suite in suites.items():
            print(f"  {label} ({len(suite)} tests)")
            r = measure(stage, suite, args.keep_going)
            results[stage][label] = r
            if r is None:
                sys.exit(f"stage {stage} failed; rerun with --keep-going to continue")
            print(f"    -> {r['passed']}/{r['n']} pass, {r['cycles']} cycles")

    print("\nSUMMARY (cycles; correctness in brackets)")
    header = f"  {'stage':6}"
    for label in suites:
        header += f"{label:>28}"
    print(header)
    for stage in args.stages:
        line = f"  {stage:<6}"
        for label in suites:
            r = results[stage][label]
            ok = "ok" if r["failed"] == 0 and r["missing"] == 0 else f"{r['failed']}F{r['missing']}X"
            line += f"{r['cycles']:>18} [{ok}]"
        print(line)

    print("\n  Each stage is a strict superset of the one above it, so a cycle count")
    print("  that does not fall when a feature is added means the feature did not")
    print("  help on that workload. Compare the two columns: a feature can pay on")
    print("  one suite and not the other.")


if __name__ == "__main__":
    main()
