#!/usr/bin/env python3
"""All of the project's statistics, from one place.

Every number this project reports comes out of one of three measurements. This
is the single entry point that runs them, so nobody has to remember which
script does what.

  python3 scripts/stats.py static          what is in the compiled binaries
  python3 scripts/stats.py cycles          cycles, CPI, overhead per folder
  python3 scripts/stats.py stages          the feature ladder, cycles + area + fmax
  python3 scripts/stats.py all             all three, in that order

Options:
  --synth        re-run synthesis per stage (slow) instead of reusing fmax.csv
  --stages LIST  which stages the ladder covers (default 0..6)
  --csv PATH     write the per-test rows (cycles, stages)

The three measurements are separate programs on purpose: one reads compiled
binaries, one reads the saved simulation results, one runs simulations. This
wrapper only decides what to run and in what order.
"""

import argparse
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
BENCH = os.path.join(REPO, "code", "benchmarks")
PYTHON = sys.executable


def run(script, args, title):
    print(f"\n{'=' * 72}\n== {title}\n{'=' * 72}", flush=True)
    path = os.path.join(HERE, script)
    return subprocess.run([PYTHON, path] + args).returncode


def static(args):
    files = args.files
    if not files:
        # every compiled test we build ourselves
        files = []
        for sub in ("branch_tests", "macro_op_tests", "ras_tests"):
            d = os.path.join(BENCH, sub)
            if not os.path.isdir(d):
                continue
            for f in sorted(os.listdir(d)):
                if f.endswith(".elf"):
                    dump = os.path.join("/tmp", f[:-4] + ".objdump")
                    with open(dump, "w") as fh:
                        subprocess.run(["riscv64-elf-objdump", "-d",
                                        os.path.join(d, f)], stdout=fh)
                    files.append(dump)
    if not files:
        print("no binaries to analyse (make bench-build first)")
        return 1
    return run("objdump_analysis.py", files, "static: what is in the binaries")


def cycles(args):
    extra = ["--csv", args.csv] if args.csv else []
    return run("compare_suites.py", extra, "cycles: per folder")


def stages(args):
    extra = ["--stages"] + args.stages.split() if args.stages else []
    if args.synth:
        extra.append("--synth")
    if args.csv:
        extra += ["--csv", args.csv]
    return run("stage_sweep.py", extra, "stages: the feature ladder")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("what", nargs="?", default="all",
                    choices=["static", "cycles", "stages", "all"])
    ap.add_argument("files", nargs="*", help="objdump listings for 'static'")
    ap.add_argument("--synth", action="store_true")
    ap.add_argument("--stages", help="e.g. '4 5 6'")
    ap.add_argument("--csv")
    args = ap.parse_args()

    if args.what in ("static", "all"):
        static(args)
    if args.what in ("cycles", "all"):
        cycles(args)
    if args.what in ("stages", "all"):
        stages(args)


if __name__ == "__main__":
    main()
