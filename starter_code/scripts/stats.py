#!/usr/bin/env python3
"""All of the project's statistics, from one entry point.

  python3 scripts/stats.py static|cycles|stages|all [--synth] [--stages "4 5 6"] [--csv PATH]

static reads compiled binaries, cycles reads verif/_results.txt, stages runs the
ladder. Each is a separate program; this wrapper decides what to run and in what
order.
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
    if args.fmax:
        extra.append("--fmax")
    if args.fuse_v2 is not None:
        extra += ["--fuse-v2", str(args.fuse_v2)]
    if getattr(args, "suite", None):
        extra += ["--suite", args.suite]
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
    ap.add_argument("--suite", default=None,
                    help="all, grader, branch or macroop")
    ap.add_argument("--fuse-v2", type=int, choices=(0, 1), default=None,
                    help="1 both fusion shapes, 0 v1 rule only (stage 3)")
    ap.add_argument("--fmax", action="store_true",
                    help="also show fmax and MIPS (EA-machine numbers only)")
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
