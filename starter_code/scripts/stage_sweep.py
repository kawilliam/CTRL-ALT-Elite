#!/usr/bin/env python3
"""Measure every CORE_STAGE on the same suite.

    0 baseline pipeline   2 + pre-decoder   3 + BHT/BTB
    1 + load-use fix      4 + early resolution (branches and jalr)
                          5 + return-address stack

  python3 scripts/stage_sweep.py [--stages 3 4 5] [--suite all|grader|branch|ras|macroop]
                                 [--synth] [--keep-going] [--csv PATH]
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

STAGE_NAMES = {
    0: "baseline",
    1: "predictor + RAS",
    2: "early resolution + load fix",
    3: "macro-op fusion",
}

def stage_label(stage):
    """'load-use fix (1)' -- the name carries the meaning, the number the order."""
    name = STAGE_NAMES.get(stage)
    return f"{name} ({stage})" if name else f"stage {stage}"


def stage_label_v(stage, fuse_v2):
    """Same, plus the fusion rule when it matters."""
    label = stage_label(stage)
    return label if stage < 3 or fuse_v2 == 1 else label + " v1-rule"


HERE = os.path.dirname(os.path.abspath(__file__))          # <repo>/scripts
REPO = os.path.dirname(HERE)                               # <repo>/starter_code
BENCH = os.path.join(REPO, "code", "benchmarks")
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


def run_one(stage, name, test_dir, fuse_v2=1):
    cmd = ["make", "run", "-C", VERIF, "TEST_DIR=" + test_dir, "TEST=" + name,
           "STAGE=" + str(stage), "FUSE_V2=" + str(fuse_v2)]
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


def measure(stage, suite, keep_going=False, fuse_v2=1):
    per, dead = {}, []
    for name, test_dir in suite:
        r = run_one(stage, name, test_dir, fuse_v2)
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

    Written by synthesis/fmax_sweep.sh and synthesis/local_synth.sh, one row per
    stage. If a stage appears twice, the last row wins.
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
            out[stage] = (row.get("area_um2", ""), row.get("cells", ""),
                          row.get("fmax_mhz", ""), row.get("script", ""))
    return out


def geomean(values):
    values = [v for v in values if v > 0]
    return math.exp(sum(math.log(v) for v in values) / len(values)) if values else 0.0


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--stages", nargs="+", type=int, default=[0, 1, 2, 3])
    ap.add_argument("--suite", default="all",
                    choices=["all", "grader", "branch", "macroop"])
    ap.add_argument("--keep-going", action="store_true")
    ap.add_argument("--csv", help="write one row per (stage, suite, program)")
    ap.add_argument("--fmax", action="store_true",
                    help="show fmax and MIPS. They come from the laptop flow, "
                         "which has no buffering or wire loads, so they describe "
                         "path structure, not silicon; off by default.")
    ap.add_argument("--fuse-v2", type=int, choices=(0, 1), default=1,
                    help="1 fuses the mirrored addi+branch form, 0 uses the v1 "
                         "rule only. Only reachable from CORE_STAGE 3.")
    ap.add_argument("--synth", action="store_true",
                    help="run scripts/synth_local.sh per stage first, so the "
                         "fmax and area columns are measured rather than stale")
    args = ap.parse_args()

    FOLDERS = {"grader": "grader_tests", "branch": "branch_tests",
               "macroop": "macro_op_tests"}
    suites = {}
    for label, sub in FOLDERS.items():
        if args.suite in ("all", label):
            suites[label] = discover(os.path.join(BENCH, sub), "benchmarks/" + sub)
    for name, s in suites.items():
        if not s:
            sys.exit(f"no .x images found for suite '{name}'")

    results, base = {}, {}
    for stage in args.stages:
        print(f"\n=== STAGE {stage} ===")
        if args.synth:
            script = os.path.join(REPO, "scripts", "synth_local.sh")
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
            r = measure(stage, suite, args.keep_going, args.fuse_v2)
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
    print("  CPI = cycles / instructions.")
    if args.fmax:
        print("  MIPS = fmax / CPI, instructions per second in millions. Both this")
        print("  and fmax come from the laptop flow -- no buffering, no wire")
        print("  loads -- so they rank path structure, not silicon. Use librelane")
        print("  on an EA machine for a frequency worth quoting.")
    else:
        print("  fmax and MIPS are hidden: this flow cannot measure frequency.")
        print("  Pass --fmax to see the structural numbers anyway.")
    for label in suites:
        print(f"\n  {label}")
        if args.fmax:
            print(f"  {'stage':<26}{'total cycles':>14}{'speedup':>10}{'CPI':>7}"
                  f"{'overhead':>10}{'fmax MHz':>10}{'MIPS':>8}{'area um2':>12}{'correct':>10}")
        else:
            print(f"  {'stage':<26}{'total cycles':>14}{'speedup':>10}{'CPI':>7}"
                  f"{'overhead':>10}{'area um2':>12}{'correct':>10}")
        prev = None
        for stage in args.stages:
            r = results[stage][label]
            if not r["per"]:
                print(f"  {stage_label_v(stage, args.fuse_v2):<26}{'--':>14}")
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
            cpi = cycles / insn if insn else 0.0
            # Instructions per second: the one number that combines both. A
            # lower CPI and a higher clock both raise it, which is what a
            # reader actually wants to compare between stages.
            mips_s = f"{float(fmax) / cpi:.1f}" if (fmax and cpi) else "--"
            if args.fmax:
                print(f"  {stage_label_v(stage, args.fuse_v2):<26}{cycles:>14}{speed:>9.3f}x{cpi:>7.2f}"
                      f"{over:>9.1f}%{fmax_s:>10}{mips_s:>8}{area_s:>12}{corr:>10}")
            else:
                print(f"  {stage_label_v(stage, args.fuse_v2):<26}{cycles:>14}{speed:>9.3f}x{cpi:>7.2f}"
                      f"{over:>9.1f}%{area_s:>12}{corr:>10}")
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
