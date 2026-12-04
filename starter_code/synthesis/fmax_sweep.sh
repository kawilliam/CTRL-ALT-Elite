#!/bin/bash
# fmax_sweep.sh -- map rv_core once, then find the clock period where slack hits zero.
#
# Run from starter_code/. Requires the EA-machine toolchain: yosys + the slang
# plugin (plugin -i slang) and OpenSTA (sta). Neither is available on the
# development laptop, which is why this script exists rather than a measured
# number in the report.
#
# For the fusion A/B, run this script twice -- once with FUSE_ENABLE = 1'b0 and
# once with 1'b1 in code/rv_core.sv -- and compare the two fmax figures. The
# feature pays in time only while f_max(on) / f_max(off) > 1048/1339 = 0.782.

set -e
PERIODS="${PERIODS:-10 8 6 5 4 3 2.5 2}"
SCRIPT="${SCRIPT:-synthesis/synthesis.ys}"
STAGE="${STAGE:-5}"
if [ "$SCRIPT" = "synthesis/synthesis_nomem.ys" ]; then
    NETLIST="${NETLIST:-synth_nomem.v}"
else
    NETLIST="${NETLIST:-synth.v}"
fi
export NETLIST

SYNTH_YS="$(mktemp -t synth_stage.XXXXXX.ys)"
sed "s/read_slang -D SYNTHESIS/read_slang -D SYNTHESIS -D CORE_STAGE_DEFAULT=$STAGE/" \
    "$SCRIPT" > "$SYNTH_YS"
echo "=== mapping (yosys): $SCRIPT, CORE_STAGE=$STAGE ==="
yosys "$SYNTH_YS" > synthesis/yosys.log 2>&1 || {
    echo "yosys failed; see synthesis/yosys.log"; exit 1; }
echo "script: $SCRIPT  (synthesis_nomem.ys = pipeline only, memory blackboxed)"
area=$(grep -o "Chip area for module '[^']*': [0-9.]*" synthesis/yosys.log | tail -1 | awk '{print $NF}')
cells=$(grep -oE "Number of cells: *[0-9]+" synthesis/yosys.log | tail -1 | awk '{print $NF}')
echo "area: ${area:-unknown} um^2   cells: ${cells:-unknown}   netlist: $NETLIST"

printf '%-12s %-14s %-12s %-10s\n' "constraint" "slack_ns" "period_min" "fmax_MHz"
pmins=""
for P in $PERIODS; do
    out=$(PERIOD=$P NETLIST=$NETLIST sta -exit synthesis/timing.tcl 2>&1)
    slack=$(echo "$out"  | awk '/RESULT worst_slack_ns/{print $4}')
    pmin=$(echo "$out"   | awk '/RESULT period_min_ns/{print $4}')
    fmax=$(echo "$out"   | awk '/RESULT fmax_mhz/{print $4}')
    printf '%-12s %-14s %-12s %-10s\n' "${P}ns" "$slack" "$pmin" "$fmax"
    [ -n "$pmin" ] && pmins="$pmins $pmin"
done

# The best achievable period is the smallest period_min the sweep produced;
# fmax follows from it. One row per (stage, script) so the analysis scripts can
# put frequency beside CPI in the same table.
best=$(printf '%s\n' $pmins | sort -g | head -1)
if [ -n "$best" ]; then
    best_fmax=$(awk -v p="$best" 'BEGIN{printf "%.1f", 1000/p}')
    echo
    echo "RESULT best period ${best} ns  ->  ${best_fmax} MHz"
    fcsv=synthesis/fmax.csv
    [ -f "$fcsv" ] || echo "stage,script,area_um2,cells,fmax_mhz,period_min_ns" > "$fcsv"
    echo "${STAGE},$(basename "$SCRIPT"),${area:-},${cells:-},${best_fmax},${best}" >> "$fcsv"
    echo "recorded in $fcsv"
fi

echo
echo "fmax is the value at the constraint where slack crosses 0 (period_min == constraint)."
echo "Compare against the FUSE_ENABLE=0 run: fusion pays only while the ratio > 0.782."
