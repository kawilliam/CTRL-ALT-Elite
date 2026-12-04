#!/bin/bash
# local_synth.sh [stage] -- sky130 area AND timing on a laptop, without librelane.
#
# Area comes from yosys; timing comes from OpenSTA in a container, because the
# `sta` command inside yosys 0.71 is a stub. Both are recorded in
# synthesis/fmax.csv, which code/benchmarks/stage_sweep.py reads, so the sweep
# table shows area and frequency beside cycles.
#
# The frequency is structurally meaningful, not silicon-accurate: this flow has
# no fanout buffering and no wire-load model, so a wide net reports tens of
# nanoseconds of delay on a single gate. Use it to see WHICH path is critical,
# and librelane on an EA machine for a number worth quoting.
#
# Environment: NO_STA=1 skips timing, PERIOD=<ns> sets the constraint (10).
#
# Two shims make the RTL readable by yosys' own frontend, which has no package
# support and no `inside` operator. Both are semantically identical to the
# source, and they are applied to a temporary copy:
#
#   import frontend_pkg::*;  ->  localparam CFI_* + logic [1:0] in place of cfi_t
#   x inside {a, b}          ->  (x == a) || (x == b)
#
# Requires: brew install yosys
set -e
STAGE="${1:-6}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"

# Preflight. The toolchain is deliberately not vendored, so say what is missing
# rather than dying halfway through with a command-not-found.
command -v yosys >/dev/null 2>&1 || {
    echo "yosys not found. Install it first:  brew install yosys" >&2
    echo "(or run this on a machine that has it; area and fmax are optional)" >&2
    exit 2
}
if [ "${NO_STA:-0}" != "1" ] && ! command -v docker >/dev/null 2>&1; then
    echo "docker not found: area will be measured, fmax will be left empty." >&2
    echo "Install Docker Desktop, or set NO_STA=1 to skip timing quietly." >&2
fi
WORK="$(mktemp -d -t synthlocal.XXXXXX)"
LIB="$REPO/synthesis/sky130nm.lib"

cp "$REPO"/code/*.sv "$REPO"/code/*.svh "$WORK"/ 2>/dev/null || true
rm -f "$WORK/frontend_pkg.sv"

python3 - "$WORK" <<'PY'
import io, glob, os, re, sys
work = sys.argv[1]
DECL = ("  // shim: yosys has no package import\n"
        "  localparam logic [1:0] CFI_NONE = 2'd0;\n"
        "  localparam logic [1:0] CFI_BRANCH = 2'd1;\n"
        "  localparam logic [1:0] CFI_JAL = 2'd2;\n"
        "  localparam logic [1:0] CFI_JALR = 2'd3;\n")
for p in ("pre_decode.sv", "rv_core.sv"):
    f = os.path.join(work, p)
    s = io.open(f, encoding="utf-8").read()
    s = re.sub(r"^[ \t]*import frontend_pkg::\*;[ \t]*\n", "", s, flags=re.M)
    s = s.replace("cfi_t", "logic [1:0]")
    m = re.search(r"\n\)\s*;\n", s)
    s = s[:m.end()] + DECL + s[m.end():]
    io.open(f, "w", encoding="utf-8").write(s)

pat = re.compile(r"\(([^()]+?)\s+inside\s+\{([^{}]+)\}\)")
def repl(m):
    expr = m.group(1).strip()
    return "(" + " || ".join(f"{expr} == {i.strip()}" for i in m.group(2).split(",")) + ")"
for f in glob.glob(os.path.join(work, "*.sv")):
    s = io.open(f, encoding="utf-8").read()
    new, k = pat.subn(repl, s)
    if k:
        io.open(f, "w", encoding="utf-8").write(new)
PY

SRCS="rv_core.sv pre_decode.sv bht.sv btb.sv ras.sv branch_control.sv decode.sv alu.sv \
fetch.sv igen.sv main_memory.sv memory.sv memory_controller.sv control.sv register_file.sv \
stall_flush_logic.sv writeback.sv dx_reg.sv fd_reg.sv mwb_reg.sv xm_reg.sv"

cat > "$WORK/synth.ys" <<YS
verilog_defaults -add -I.
read_verilog -sv -D SYNTHESIS -D CORE_STAGE_DEFAULT=$STAGE $SRCS
hierarchy -check -top rv_core
proc; opt
memory; opt
fsm; opt
techmap; opt
flatten; opt
dfflibmap -liberty $LIB
abc -liberty $LIB -D 10000 -script "+strash;dch;map -B 0.9;topo;stime -c;buffer -c;upsize -c;dnsize -c;stime -p"
setundef -zero
splitnets
opt_clean -purge
stat -liberty $LIB
write_verilog -noattr netlist.v
YS

out=$(cd "$WORK" && yosys synth.ys 2>&1)
area=$(printf '%s' "$out" | grep -o "Chip area for module '\\\\rv_core': [0-9.]*" | tail -1 | awk '{print $NF}')
cells=$(printf '%s' "$out" | grep -oE "[0-9]+ +[0-9.E+]+ cells" | tail -1 | awk '{print $1}')
if [ -z "$area" ]; then
    echo "$out" | grep -E "^ERROR" | head -3
    echo "synthesis failed (work dir kept: $WORK)"; exit 1
fi

echo "stage $STAGE: area ${area} um^2, cells ${cells:-?}"

fmax=""; pmin=""; netlist=""
if [ "${NO_STA:-0}" != "1" ] && command -v docker >/dev/null 2>&1; then
    cp "$WORK"/netlist.v "$REPO/synth.v"
    echo "timing: OpenSTA in docker (period ${PERIOD:-10} ns)"
    out=$(cd "$REPO" && docker run --rm --platform linux/amd64 -v "$REPO":/work -w /work \
        -e PERIOD="${PERIOD:-10}" -e NETLIST=synth.v \
        --entrypoint /OpenSTA/build/sta openroad/opensta:latest \
        -exit synthesis/timing.tcl 2>&1)
    fmax=$(printf '%s' "$out" | awk '/RESULT fmax_mhz/{print $4}')
    pmin=$(printf '%s' "$out" | awk '/RESULT period_min_ns/{print $4}')
    if [ -n "$fmax" ]; then
        echo "  fmax ${fmax} MHz (period_min ${pmin} ns)"
        echo "  note: no fanout buffering and no wire loads, so treat this as"
        echo "        path structure, not a number to quote (see synthesis/README.md)"
    else
        printf '%s' "$out" | grep -iE "^Error" | head -2
        echo "  STA failed; area recorded, fmax left empty"
    fi
    netlist="yosys-shim+opensta"
else
    echo "timing skipped (NO_STA set or docker missing)"
    netlist="yosys-shim"
fi

csv="$REPO/synthesis/fmax.csv"
[ -f "$csv" ] || echo "stage,script,area_um2,cells,fmax_mhz,period_min_ns" > "$csv"
# replace any previous row for this stage, so re-running does not accumulate
grep -v "^${STAGE}," "$csv" > "$csv.tmp" && mv "$csv.tmp" "$csv"
echo "$STAGE,${netlist},${area},${cells:-},${fmax},${pmin}" >> "$csv"
echo "recorded in synthesis/fmax.csv"
rm -rf "$WORK"
