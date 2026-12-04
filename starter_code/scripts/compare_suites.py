#!/usr/bin/env python3
"""Cycles, CPI and overhead per benchmark folder.

Reads verif/_results.txt (one row per test per run; the latest row wins) and
groups tests by the folder holding their image: graded, branch, macro_op, ras,
directed.

  python3 scripts/compare_suites.py [--csv out.csv]
"""

import argparse
import csv
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))          # <repo>/scripts
REPO = os.path.dirname(HERE)                               # <repo>/starter_code
BENCH = os.path.join(REPO, "code", "benchmarks")
DEFAULT_RESULTS = os.path.join(REPO, "verif", "_results.txt")


def load_rows(path):
    """{test: (cycles, stalls, cpi)} keeping the last row seen for each test."""
    if not os.path.exists(path):
        sys.exit(f"results file not found: {path}\nrun 'make sim-all -C verif/' first")
    rows = {}
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            parts = line.split()
            if len(parts) < 8 or parts[3] not in ("PASS", "FAIL"):
                continue
            try:
                cycles, stalls, cpi = int(parts[4]), int(parts[5]), float(parts[7])
            except ValueError:
                continue
            if cpi > 0:
                rows[parts[0]] = (cycles, stalls, cpi)
    return rows


GROUPS = {"graded": "grader_tests", "branch": "branch_tests",
          "macro_op": "macro_op_tests", "ras": "ras_tests"}


def classify(name):
    for label, sub in GROUPS.items():
        if os.path.exists(os.path.join(BENCH, sub, name + ".x")):
            return label
    return "directed"


def geomean(values):
    values = [v for v in values if v > 0]
    return math.exp(sum(math.log(v) for v in values) / len(values)) if values else 0.0


def report(title, rows):
    """rows: list of (name, cycles, insn, stalls, cpi). Returns a summary dict."""
    print(f"\n{title}  ({len(rows)} tests)")
    print(f"  {'program':18}{'cycles':>8}{'insn':>8}{'CPI':>7}{'stalls':>8}{'over%':>7}{'gmean':>7}")
    for name, cycles, insn, stalls, cpi in sorted(rows, key=lambda r: -r[1]):
        over = 100.0 * (cycles - insn) / cycles if cycles else 0.0
        print(f"  {name:18}{cycles:8}{insn:8}{cpi:7.2f}{stalls:8}{over:7.1f}"
              f"{(insn / cycles if cycles else 0):7.3f}")
    total_c = sum(r[1] for r in rows)
    total_i = sum(r[2] for r in rows)
    total_s = sum(r[3] for r in rows)
    over = total_c - total_i
    agg = total_c / total_i if total_i else 0.0
    print(f"  {'TOTAL':18}{total_c:8}{total_i:8}{agg:7.2f}{total_s:8}"
          f"{100.0 * over / total_c if total_c else 0:7.1f}")
    print(f"  aggregate CPI {agg:.3f} | mean CPI {sum(r[4] for r in rows) / len(rows):.3f}"
          f" | geomean CPI {geomean([r[4] for r in rows]):.3f}"
          f" | overhead {over} cycles ({100.0 * over / total_c:.1f}%)"
          f" | stalls {total_s} ({100.0 * total_s / total_c:.1f}%)")
    return {"n": len(rows), "cycles": total_c, "insn": total_i, "stalls": total_s,
            "agg": agg, "mean": sum(r[4] for r in rows) / len(rows),
            "gmean": geomean([r[4] for r in rows]), "over": over,
            "over_pct": 100.0 * over / total_c if total_c else 0.0,
            "len": total_c / len(rows)}


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--results", default=DEFAULT_RESULTS)
    ap.add_argument("--all", action="store_true", help="also print the directed tests")
    ap.add_argument("--csv", help="write one row per test to this file")
    args = ap.parse_args()

    raw = load_rows(args.results)
    groups = {k: [] for k in GROUPS}
    groups["directed"] = []
    for name, (cycles, stalls, cpi) in raw.items():
        groups[classify(name)].append(
            (name, cycles, round(cycles / cpi), stalls, cpi))

    print(f"source: {os.path.relpath(args.results, REPO)}")
    summaries = {}
    for key, title in (("graded", "GRADER TESTS (the graded workloads)"),
                       ("branch", "BRANCH TESTS"),
                       ("macro_op", "MACRO-OP TESTS"),
                       ("ras", "RAS TESTS")):
        if groups[key]:
            summaries[key] = report(title, groups[key])
    if groups["directed"] and (args.all or not summaries):
        report("DIRECTED TESTS", groups["directed"])

    if len(summaries) > 1:
        print("\nCOMPARISON")
        print(f"  {'group':10}{'tests':>7}{'cycles':>9}{'insn':>8}{'CPI':>7}"
              f"{'mean CPI':>10}{'overhead':>10}")
        for key in GROUPS:
            if key not in summaries:
                continue
            r = summaries[key]
            print(f"  {key:10}{r['n']:>7}{r['cycles']:>9}{r['insn']:>8}"
                  f"{r['agg']:>7.2f}{r['mean']:>10.3f}{r['over_pct']:>9.1f}%")

    if args.csv:
        with open(args.csv, "w", newline="", encoding="utf-8") as fh:
            w = csv.writer(fh)
            w.writerow(["group", "program", "cycles", "instructions", "cpi",
                        "stalls", "overhead_cycles", "overhead_pct"])
            for key, rows in groups.items():
                for name, cycles, insn, stalls, cpi in sorted(rows):
                    over = cycles - insn
                    w.writerow([key, name, cycles, insn, f"{cpi:.2f}", stalls,
                                over, f"{100.0 * over / cycles:.1f}" if cycles else "0.0"])
        print(f"\nwrote {args.csv}")


if __name__ == "__main__":
    main()
