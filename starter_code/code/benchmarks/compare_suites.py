#!/usr/bin/env python3
"""Compare CPI, cycles and overhead between the instructor's graded programs and our kernels.

Reads verif/_results.txt (the harness appends one row per test per run), keeps
the most recent result for each test, and groups tests by which directory holds
their memory image:

  instructor   code/benchmarks/professor/<name>.x   -- the graded workloads
  local        code/benchmarks/<name>.x             -- kernels written here
  directed     neither                              -- rv32ui / pipeline tests

Reported per group:

  cycles, instructions, CPI          per test
  aggregate CPI                      total cycles / total instructions
  mean CPI                           average of the per-test values
  geometric mean CPI                 nth root of the product; each program
                                     weighs the same regardless of its length
  overhead cycles                    cycles - instructions, and its share
  stall share                        stall cycles as a share of cycles

Mean and geometric mean differ because one long program dominates a raw sum:
in the instructor suite Fibonacci is 43% of the total cycles, so the aggregate
describes Fibonacci while the geometric mean describes a typical program.

Usage:
    python3 code/benchmarks/compare_suites.py [--all] [--csv out.csv]
"""

import argparse
import csv
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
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


def classify(name):
    if os.path.exists(os.path.join(HERE, "professor", name + ".x")):
        return "instructor"
    if os.path.exists(os.path.join(HERE, name + ".x")):
        return "local"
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
    groups = {"instructor": [], "local": [], "directed": []}
    for name, (cycles, stalls, cpi) in raw.items():
        groups[classify(name)].append(
            (name, cycles, round(cycles / cpi), stalls, cpi))

    print(f"source: {os.path.relpath(args.results, REPO)}")
    summaries = {}
    for key, title in (("instructor", "INSTRUCTOR PROGRAMS (graded workloads)"),
                       ("local", "OUR KERNELS")):
        if groups[key]:
            summaries[key] = report(title, groups[key])
    if groups["directed"] and (args.all or not summaries):
        report("DIRECTED TESTS", groups["directed"])

    if "instructor" in summaries and "local" in summaries:
        i, l = summaries["instructor"], summaries["local"]
        print("\nCOMPARISON")
        print(f"  {'':24}{'instructor':>12}{'ours':>12}")
        for label, key, fmt in (("tests", "n", "{:d}"),
                                ("total cycles", "cycles", "{:d}"),
                                ("total instructions", "insn", "{:d}"),
                                ("aggregate CPI", "agg", "{:.3f}"),
                                ("mean CPI", "mean", "{:.3f}"),
                                ("geomean CPI", "gmean", "{:.3f}"),
                                ("overhead cycles", "over", "{:d}"),
                                ("overhead share (%)", "over_pct", "{:.1f}"),
                                ("mean length (cycles)", "len", "{:.0f}")):
            print(f"  {label:24}{fmt.format(i[key]):>12}{fmt.format(l[key]):>12}")
        print(f"\n  our kernels run {i['len'] / l['len']:.1f}x shorter on average, which inflates")
        print(f"  their CPI: the 4-cycle fill is amortised over fewer instructions.")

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
