#!/usr/bin/env python3
"""Compare CPI and cycles between the instructor's graded programs and our kernels.

Reads verif/_results.txt, which the harness appends to (one row per test per
run), keeps the most recent result for each test, and groups the tests by which
directory holds their memory image:

  instructor   code/benchmarks/professor/<name>.x   -- the graded workloads
  local        code/benchmarks/<name>.x             -- kernels written here
  directed     neither                              -- rv32ui / pipeline tests

For each group it prints per-test cycles, retired instructions and CPI, then
the two averages that matter:

  aggregate CPI  total cycles / total instructions   (time-weighted)
  mean CPI       average of the per-test values      (program-weighted)

Both are reported because they answer different questions: the aggregate says
how the suite performs, the mean says how a typical program performs, and short
programs dominate the second one.

Usage:
    python3 code/benchmarks/compare_suites.py [--results PATH] [--all]

--all also prints the directed tests.
"""

import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DEFAULT_RESULTS = os.path.join(REPO, "verif", "_results.txt")


def load_rows(path):
    """Return {test: (cycles, cpi)} keeping the last row seen for each test."""
    if not os.path.exists(path):
        sys.exit(f"results file not found: {path}\n"
                 f"run 'make sim-all -C verif/' first")
    rows = {}
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            parts = line.split()
            if len(parts) < 8:
                continue
            name, verdict = parts[0], parts[3]
            if verdict not in ("PASS", "FAIL"):
                continue
            try:
                cycles, cpi = int(parts[4]), float(parts[7])
            except ValueError:
                continue
            if cpi <= 0:
                continue
            rows[name] = (cycles, cpi)
    return rows


def classify(name):
    if os.path.exists(os.path.join(HERE, "professor", name + ".x")):
        return "instructor"
    if os.path.exists(os.path.join(HERE, name + ".x")):
        return "local"
    return "directed"


def report(title, rows):
    """rows: list of (name, cycles, insn, cpi). Returns a summary dict."""
    print(f"\n{title}  ({len(rows)} tests)")
    print(f"  {'program':18}{'cycles':>8}{'insn':>8}{'CPI':>7}")
    for name, cycles, insn, cpi in sorted(rows, key=lambda r: -r[1]):
        print(f"  {name:18}{cycles:8}{insn:8}{cpi:7.2f}")
    total_c = sum(r[1] for r in rows)
    total_i = sum(r[2] for r in rows)
    mean_cpi = sum(r[3] for r in rows) / len(rows)
    agg = total_c / total_i if total_i else 0.0
    print(f"  {'TOTAL':18}{total_c:8}{total_i:8}{agg:7.2f}")
    print(f"  aggregate CPI {agg:.3f}   mean CPI {mean_cpi:.3f}   "
          f"mean length {total_c / len(rows):.0f} cycles")
    return {"n": len(rows), "cycles": total_c, "insn": total_i,
            "agg": agg, "mean": mean_cpi,
            "len": total_c / len(rows)}


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--results", default=DEFAULT_RESULTS,
                    help="results file (default: verif/_results.txt)")
    ap.add_argument("--all", action="store_true",
                    help="also print the directed tests")
    args = ap.parse_args()

    raw = load_rows(args.results)
    groups = {"instructor": [], "local": [], "directed": []}
    for name, (cycles, cpi) in raw.items():
        insn = round(cycles / cpi)
        groups[classify(name)].append((name, cycles, insn, cpi))

    print(f"source: {os.path.relpath(args.results, REPO)}")
    summaries = {}
    for key, title in (("instructor", "INSTRUCTOR PROGRAMS (graded workloads)"),
                       ("local", "OUR KERNELS")):
        if groups[key]:
            summaries[key] = report(title, groups[key])
    if args.all and groups["directed"]:
        report("DIRECTED TESTS", groups["directed"])

    if "instructor" in summaries and "local" in summaries:
        i, l = summaries["instructor"], summaries["local"]
        print("\nCOMPARISON")
        print(f"  {'':22}{'instructor':>12}{'ours':>12}")
        print(f"  {'tests':22}{i['n']:>12}{l['n']:>12}")
        print(f"  {'total cycles':22}{i['cycles']:>12}{l['cycles']:>12}")
        print(f"  {'total instructions':22}{i['insn']:>12}{l['insn']:>12}")
        print(f"  {'aggregate CPI':22}{i['agg']:>12.3f}{l['agg']:>12.3f}")
        print(f"  {'mean CPI':22}{i['mean']:>12.3f}{l['mean']:>12.3f}")
        print(f"  {'mean length (cycles)':22}{i['len']:>12.0f}{l['len']:>12.0f}")
        print(f"\n  our kernels run {i['len'] / l['len']:.1f}x shorter on average, which")
        print(f"  inflates their CPI: fixed costs (the 4-cycle fill above all) are")
        print(f"  amortised over fewer instructions.")


if __name__ == "__main__":
    main()
