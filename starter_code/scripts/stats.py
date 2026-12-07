#!/usr/bin/env python3
"""The project's statistics, for the one configuration it ships.

  python3 scripts/stats.py static    what is in the compiled binaries
  python3 scripts/stats.py cycles    cycles, CPI, stalls per test and per folder
  python3 scripts/stats.py all       both

There is no stage option: the feature ladder lived on a branch and is kept
there. This core is the configuration that was chosen from it.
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
    return subprocess.run([PYTHON, os.path.join(HERE, script)] + args).returncode


def static(_args):
    files = []
    for sub in ("branch_tests", "macro_op_tests"):
        d = os.path.join(BENCH, sub)
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".elf"):
                dump = os.path.join("/tmp", f[:-4] + ".objdump")
                with open(dump, "w") as fh:
                    subprocess.run(["riscv64-elf-objdump", "-d", os.path.join(d, f)],
                                   stdout=fh)
                files.append(dump)
    if not files:
        print("no binaries to analyse (make bench-build first)")
        return 1
    return run("objdump_analysis.py", files, "static: what is in the binaries")


def cycles(args):
    return run("compare_suites.py", ["--csv", args.csv] if args.csv else [],
               "cycles: per test and per folder")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("what", nargs="?", default="all", choices=["static", "cycles", "all"])
    ap.add_argument("files", nargs="*")
    ap.add_argument("--csv")
    args = ap.parse_args()
    if args.what in ("static", "all"):
        static(args)
    if args.what in ("cycles", "all"):
        cycles(args)


if __name__ == "__main__":
    main()
