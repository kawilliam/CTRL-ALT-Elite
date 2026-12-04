#!/usr/bin/env python3
"""Build every stage of the core and measure the same suites on each.

The core has a CORE_STAGE parameter (code/rv_core.sv) that rebuilds it at any
point in its history:

    0 bare pipeline          3 + early resolution
    1 + pre-decoder          4 + load-use forwarding
    2 + BHT/BTB              5 + jalr in decode
                             6 + return-address stack

This runs each stage against two suites -- our kernels and the instructor's
graded programs -- and reports, per stage and per suite:

  total cycles              the raw sum (one long program dominates it)
  geomean speedup           nth root of the product of per-program ratios
                            versus the first stage measured; each program
                            weighs the same, so it describes a typical program
  overhead                  cycles - instructions, and its share
  correctness               pass count, and any test that produced no result

It also warns when a stage costs more cycles than the one below it, which
means either a wrong measurement or a regression: each stage is meant to be a
strict superset of the previous one.

Usage:
    python3 code/benchmarks/stage_sweep.py                  # all stages, both suites
    python3 code/benchmarks/stage_sweep.py --stages 4 5
    python3 code/benchmarks/stage_sweep.py --suite instructor --csv stages.csv
    python3 code/benchmarks/stage_sweep.py --keep-going     # don't stop on a dead test
"""

import argparse
import csv
import glob
import math
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
VERIF = os.path.join(REPO, "verif")
SYNTH_CSV = os.path.join(REPO, "synthesis", "fmax.csv")

NUM = r"\s*:\s*([0-9.]+)"
CYCLE_RE = re.compile(r"Total Cycles" + NUM)
STALL_RE = re.compile(r"Stalls" + NUM)
SQUASH_RE = re.compile(r"Squashes" + NUM)
CPI_RE = re.compile(r"CPI" + NUM)
PASS_RE = re.compile(r"Test Passed")


def discover(directory, prefix_dir):
    if not os.path.isdir(directory):
        return []
    return [(f[:-2], prefix_dir) for f in sorted(os.listdir(directory)) if f.endswith(".x")]


def rebuild(stage):
    """Force a fresh model for this stage.

    Changing CORE_STAGE only changes a Verilator -G flag, and make does not see
    that as a reason to rebuild, so without this every stage would silently be
    measured with whichever binary was built last.
    """
    for d in glob.glob(os.path.join(VERIF, "obj_dir_*")):
        shutil.rmtree(d, ignore_errors=True)


def run_one(stage, name, test_dir):
    cmd = ["make", "run", "-C", VERIF, "TEST_DIR=" + test_dir, "TEST=" + name,
           "STAGE=" + str(stage)]
    out = subprocess.run(cmd, capture_output=True, text=True).stdout
    m = CYCLE_RE.search(out)
    if not m:
        return None
    cpi = float(CPI_RE.search(out).group(1)) if CPI_RE.search(out) else 0.0
    return {"cycles": int(float(m.group(1))),
            "stalls": int(float(STALL_RE.search(out).group(1))) if STALL_RE.search(out) else 0,
            "squashes": int(float(SQUASH_RE.search(out).group(1))) if SQUASH_RE.search(out) else 0,
            "cpi": cpi,
            "insn": round(int(float(m.group(1))) / cpi) if cpi else 0,
            "passed": bool(PASS_RE.search(out))}


def measure(stage, suite, keep_going):
    per, dead = {}, []
    for name, test_dir in suite:
        r = run_one(stage, name, test_dir)
        if r is None:
            dead.append(name)
            print(f"    {name:18} no result")
            if not keep_going:
                return {"per": per, "dead": dead}
            continue
        per[name] = r
        print(f"    {name:18} {r['cycles']:6d} cyc  {'pass' if r['passed'] else 'FAIL'}")
    return {"per": per, "dead": dead}


def load_synthesis(path):
    """{stage: (area, cells, fmax_mhz, script)} from synthesis/fmax.csv.

    Written by synthesis/fmax_sweep.sh, one row per (stage, script). The full
    design row wins over the memory-blackboxed one for a given stage, because
    that is the number a buildable core would have.
    """
    out = {}
    if not os.path.exists(path):
        return out
    with open(path, newline="", encoding="utf-8") as fh:
        for row in csv.DictReader(fh):
            try:
                stage = int(row["stage"])
            except (KeyError, ValueError):
                continue
            script = row.get("script", "")
            if stage in out and "nomem" in out[stage][3] and "nomem" not in script:
                out[stage] = (row.get("area_um2", ""), row.get("cells", ""),
                              row.get("fmax_mhz", ""), script)
            elif stage not in out:
                out[stage] = (row.get("area_um2", ""), row.get("cells", ""),
                              row.get("fmax_mhz", ""), script)
    return out


def geomean(values):
    values = [v for v in values if v > 0]
    return math.exp(sum(math.log(v) for v in values) / len(values)) if values else 0.0


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--stages", nargs="+", type=int, default=[0, 1, 2, 3, 4, 5, 6])
    ap.add_argument("--suite", default="all",
                    choices=["all", "grader", "branch", "ras", "macroop"])
    ap.add_argument("--keep-going", action="store_true")
    ap.add_argument("--csv", help="write one row per (stage, suite, program)")
    ap.add_argument("--synth", action="store_true",
                    help="run synthesis/local_synth.sh per stage first, so the "
                         "fmax and area columns are measured rather than stale")
    args = ap.parse_args()

    FOLDERS = {"grader": "grader_tests", "branch": "branch_tests",
               "ras": "ras_tests", "macroop": "macro_op_tests"}
    suites = {}
    for label, sub in FOLDERS.items():
        if args.suite in ("all", label):
            suites[label] = discover(os.path.join(HERE, sub), "benchmarks/" + sub)
    for name, s in suites.items():
        if not s:
            sys.exit(f"no .x images found for suite '{name}'")

    results, base = {}, {}
    for stage in args.stages:
        print(f"\n=== STAGE {stage} ===")
        if args.synth:
            script = os.path.join(REPO, "synthesis", "local_synth.sh")
            print(f"  synthesis ({os.path.relpath(script, REPO)})")
            r = subprocess.run(["bash", script, str(stage)], capture_output=True, text=True)
            for line in (r.stdout or "").splitlines():
                if line.strip():
                    print(f"    {line}")
            if r.returncode != 0:
                for line in (r.stderr or "").splitlines():
                    if line.strip():
                        print(f"    {line}")
                print("    synthesis skipped: fmax and area stay '--' for this stage")
                print("    (the cycle counts below are unaffected)")
        rebuild(stage)
        results[stage] = {}
        for label, suite in suites.items():
            print(f"  {label} ({len(suite)} tests)")
            r = measure(stage, suite, args.keep_going)
            results[stage][label] = r
            if r["dead"] and not args.keep_going:
                sys.exit(f"stage {stage} / {label}: {', '.join(r['dead'])} produced no result")
            cycles = sum(v["cycles"] for v in r["per"].values())
            base.setdefault(label, {n: v["cycles"] for n, v in r["per"].items()})
            print(f"    -> {sum(v['passed'] for v in r['per'].values())}/{len(r['per'])} pass,"
                  f" {cycles} cycles")

    # read the synthesis results now: --synth writes them during the sweep
    synth = load_synthesis(SYNTH_CSV)
    if not synth:
        print(f"note: no synthesis data at {os.path.relpath(SYNTH_CSV, REPO)};")
        print("      fmax and area show '--' until ./synthesis/local_synth.sh")
        print("      (or --synth) has run for these stages.")

    print("\nSUMMARY")
    for label in suites:
        print(f"\n  {label}")
        print(f"  {'stage':6}{'total cycles':>14}{'geomean speedup':>18}"
              f"{'overhead':>12}{'fmax MHz':>10}{'area um2':>12}{'correct':>12}")
        prev = None
        for stage in args.stages:
            r = results[stage][label]
            if not r["per"]:
                print(f"  {stage:<6}{'--':>14}")
                continue
            cycles = sum(v["cycles"] for v in r["per"].values())
            insn = sum(v["insn"] for v in r["per"].values())
            ratios = [base[label][n] / v["cycles"] for n, v in r["per"].items()
                      if n in base[label] and v["cycles"]]
            speed = geomean(ratios)
            over = 100.0 * (cycles - insn) / cycles if cycles else 0.0
            corr = f"{sum(v['passed'] for v in r['per'].values())}/{len(r['per'])}"
            if r["dead"]:
                corr += f" ({len(r['dead'])} dead)"
            if stage in synth:
                area, _cells, fmax, _script = synth[stage]
                fmax_s = f"{float(fmax):.1f}" if fmax else "--"
                area_s = f"{float(area):.0f}" if area else "--"
            else:
                fmax_s = area_s = "--"
            print(f"  {stage:<6}{cycles:>14}{speed:>17.3f}x{over:>11.1f}%"
                  f"{fmax_s:>10}{area_s:>12}{corr:>12}")
            if prev is not None and cycles > prev:
                print(f"    WARNING: stage {stage} costs {cycles - prev} more cycles than the")
                print(f"    stage below it. Each stage is a superset, so this is either a")
                print(f"    regression or a stale build.")
            prev = cycles

    if args.csv:
        with open(args.csv, "w", newline="", encoding="utf-8") as fh:
            w = csv.writer(fh)
            w.writerow(["stage", "suite", "program", "cycles", "instructions", "cpi",
                        "stalls", "squashes", "passed"])
            for stage in args.stages:
                for label in suites:
                    for name, v in sorted(results[stage][label]["per"].items()):
                        w.writerow([stage, label, name, v["cycles"], v["insn"],
                                    f"{v['cpi']:.2f}", v["stalls"], v["squashes"],
                                    1 if v["passed"] else 0])
        print(f"\nwrote {args.csv}")


if __name__ == "__main__":
    main()
