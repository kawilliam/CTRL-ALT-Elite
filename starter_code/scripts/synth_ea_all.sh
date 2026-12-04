#!/bin/bash
# Every ladder stage through the EA flow, in one command.
#
#   ./scripts/synth_ea_all.sh            stages 0..6
#   ./scripts/synth_ea_all.sh 4 5        chosen stages
#
# Requires the EA toolchain: nix, librelane's yosys with the slang plugin, and
# OpenSTA. Run inside librelane's nix-shell from starter_code/.
#
# Writes one row per stage to synthesis/fmax.csv in the same format the laptop
# flow uses, so scripts/stats.py stages --fmax reads either without changes.
# A stage that already has a row is replaced, not duplicated.
set -u

REPO="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO" || exit 1          # the flow uses paths relative to starter_code/
CSV="$REPO/synthesis/fmax.csv"
stages=("$@")
[ ${#stages[@]} -eq 0 ] && stages=(0 1 2 3 4 5 6)

for tool in yosys sta; do
    command -v "$tool" >/dev/null 2>&1 || {
        echo "missing $tool -- this script expects the EA toolchain." >&2
        echo "On a laptop, use ./scripts/synth_local.sh instead; its numbers are" >&2
        echo "structural only and are not comparable with these." >&2
        exit 2
    }
done

[ -f "$CSV" ] || echo "stage,script,area_um2,cells,fmax_mhz,period_min_ns" > "$CSV"

for stage in "${stages[@]}"; do
    echo
    echo "=== stage $stage ==="
    out=$(STAGE="$stage" "$REPO/scripts/synth_ea.sh" 2>&1) || { echo "$out" | tail -5; continue; }
    printf '%s\n' "$out" | tail -12

    area=$(printf '%s\n' "$out" | sed -n 's/^area: \([0-9.]*\) um.*/\1/p' | tail -1)
    pmin=$(printf '%s\n' "$out" | sed -n 's/.*RESULT best period \([0-9.]*\) ns.*/\1/p' | tail -1)
    cells=$(printf '%s\n' "$out" | sed -n 's/^area: .*cells: \([0-9]*\).*/\1/p' | tail -1)
    if [ -z "$area" ] || [ -z "$pmin" ]; then
        echo "stage $stage: no area or no timing; row not written" >&2
        continue
    fi
    fmax=$(awk -v p="$pmin" 'BEGIN{printf "%.2f", 1000/p}')
    # replace any existing row for this stage
    grep -v "^$stage,sim_ea," "$CSV" > "$CSV.tmp" 2>/dev/null || true
    printf '%s,sim_ea,%s,%s,%s,%s\n' "$stage" "$area" "${cells:-}" "$fmax" "$pmin" >> "$CSV.tmp"
    mv "$CSV.tmp" "$CSV"
    echo "stage $stage: area $area um^2, ${fmax} MHz  -> $CSV"
done

echo
echo "ladder with frequency:"
python3 "$REPO/scripts/stats.py" stages --fmax 2>/dev/null | tail -12
