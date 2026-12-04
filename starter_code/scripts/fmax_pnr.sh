#!/bin/bash
# Frequency with buffers and wire capacitance, without a full P&R run.
#
#   ./scripts/fmax_pnr.sh            all four configurations
#   ./scripts/fmax_pnr.sh 3          one of them
#   PERIOD=20 ./scripts/fmax_pnr.sh  # constraint to start from
#
# Needs: yosys (with slang) to map, openroad to place and time, and the sky130
# hd liberty. On an EA machine the librelane shell has all three; set LIB if the
# flow cannot find it:
#
#   LIB=$(find "$PDK_ROOT" -name 'sky130_fd_sc_hd__tt_025C_1v80.lib' | head -1)
#
# Writes synthesis/fmax_pnr.csv so the two frequency methods stay separate. The
# synthesis-only rows in fmax.csv are not comparable with these: that flow has
# no buffers and no wire loads, and reports flip-flops with tens of ns of
# clock-to-Q as a result.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO" || exit 1
CSV="synthesis/fmax_pnr.csv"
PERIOD="${PERIOD:-20}"

stages=("$@")
[ ${#stages[@]} -eq 0 ] && stages=(0 1 2 3)

for tool in yosys openroad; do
    command -v "$tool" >/dev/null 2>&1 || {
        echo "missing $tool -- this script needs the EA toolchain." >&2
        echo "On a laptop, ./scripts/synth_local.sh still gives area; it cannot give frequency." >&2
        exit 2
    }
done

if [ -z "${LIB:-}" ]; then
    LIB=$(find "${PDK_ROOT:-/nonexistent}" -name 'sky130_fd_sc_hd__tt_025C_1v80.lib' 2>/dev/null | head -1)
fi
[ -n "${LIB:-}" ] && [ -f "$LIB" ] || {
    echo "no sky130 hd liberty found; set LIB to its path" >&2
    echo "  find \$PDK_ROOT -name 'sky130_fd_sc_hd__tt_025C_1v80.lib' | head -1" >&2
    exit 2
}

if [ -z "${LEFS:-}" ]; then
    root=$(dirname "$(dirname "$(dirname "$LIB")")")
    LEFS=$(find "$root" -name '*.lef' 2>/dev/null | tr '\n' ' ')
fi
[ -n "${LEFS:-}" ] || {
    echo "no LEF found next to $LIB; set LEFS to the .lef files" >&2
    exit 2
}
export LEFS

[ -f "$CSV" ] || echo "stage,method,period_ns,slack_ns,fmax_mhz" > "$CSV"

for stage in "${stages[@]}"; do
    echo
    echo "=== stage $stage ==="
    STAGE="$stage" "$REPO/scripts/synth_ea.sh" >/dev/null 2>&1 || {
        echo "  mapping failed for stage $stage" >&2; continue; }
    out=$(LIB="$LIB" LEFS="$LEFS" NETLIST=synth.v PERIOD="$PERIOD" TOP=rv_core \
          openroad -exit synthesis/openroad/place_sta.tcl 2>&1)
    printf '%s\n' "$out" | grep -E "^RESULT|Startpoint|Endpoint" | sed 's/^/  /'
    slack=$(printf '%s\n' "$out" | sed -n 's/.*RESULT worst_slack_ns *= *\([-0-9.]*\).*/\1/p' | tail -1)
    fmax=$(printf '%s\n' "$out" | sed -n 's/.*RESULT fmax_mhz *= *\([-0-9.]*\).*/\1/p' | tail -1)
    [ -n "$fmax" ] || { echo "  no timing for stage $stage" >&2; continue; }
    grep -v "^$stage,pnr," "$CSV" > "$CSV.tmp" 2>/dev/null || true
    printf '%s,pnr,%s,%s,%s\n' "$stage" "$PERIOD" "${slack:-}" "$fmax" >> "$CSV.tmp"
    mv "$CSV.tmp" "$CSV"
done

echo
echo "rows in $CSV:"
column -t -s, "$CSV" 2>/dev/null || cat "$CSV"
