#!/bin/bash
# Branch predictor experiments, one component at a time.
#
# Each step tries the options for one setting, keeps the one with the fewest
# total cycles (ties go to the cheaper option), and carries it into the next step:
#   1. BHT counter bits    2, 3
#   2. BHT size            16, 32, 64, 128, 256 entries
#   3. BHT organisation    direct-mapped, 2-way LRU
#   4. BTB size            2, 4, 8, 16, 32, 64 entries
#
# Usage (from starter_code):   bash verif/scripts/bp_experiments.sh
# Output: one table per step, and verif/bp_results.csv.

VERIF="$(cd "$(dirname "$0")/.." && pwd)"
CSV="$VERIF/bp_results.csv"
[ "$(uname)" = Darwin ] && export MAKEFLAGS='CFG_CXXFLAGS_COROUTINES=-std=c++20'

# Programs whose cycle count depends on the predictor.
TEST_DIRS="benchmarks/bp_tests benchmarks/grader_tests benchmarks/hazard_tests branch-prediction"

# Starting point (the defaults in rv_core.sv).
ctr=2; bht=6; ways=1; btb=6

# run <step> <option label>: build with the current settings, run every program,
# set $cycles, and add a line to the CSV.
run() {
    rm -rf "$VERIF"/obj_dir_top_tb      # clean build so the new defines are used
    local flags="-DBHT_CTR_BITS=$ctr -DBHT_INDEX_BITS=$bht -DBHT_WAYS=$ways -DBTB_INDEX_BITS=$btb"
    read cycles squashes failed < <(
        for dir in $TEST_DIRS; do
            make -C "$VERIF" --no-print-directory sim TEST_DIR="$dir" EXTRA_FLAGS="$flags" 2>&1
        done | awk '/^Total Cycles/ {c += $NF} /^Decode squashes/ {s += $NF} /Test Failed/ {f++}
                    END {print c, s, f + 0}')
    printf "  %-16s %8d %10d %8d\n" "$2" "$cycles" "$squashes" "$failed"
    echo "$1,$2,$cycles,$squashes,$failed" >> "$CSV"
}

header() { echo; echo "$1"; printf "  %-16s %8s %10s %8s\n" option cycles squashes failed; }

echo "step,option,cycles,squashes,failed" > "$CSV"

header "1. BHT counter bits (64 entries, direct-mapped)"
best=; for ctr in 2 3; do
    run counter "$ctr-bit"
    [ -z "$best" ] || [ "$cycles" -lt "$best" ] && { best=$cycles; pick=$ctr; }
done; ctr=$pick; echo "  -> keep $ctr-bit"

header "2. BHT size ($ctr-bit, direct-mapped)"
best=; for bht in 4 5 6 7 8; do
    run bht_size "$((1 << bht)) entries"
    [ -z "$best" ] || [ "$cycles" -lt "$best" ] && { best=$cycles; pick=$bht; }
done; bht=$pick; echo "  -> keep $((1 << bht)) entries"

header "3. BHT organisation ($((1 << bht)) entries, $ctr-bit)"
best=; for ways in 1 2; do
    run bht_ways "$([ $ways = 1 ] && echo direct-mapped || echo 2-way)"
    [ -z "$best" ] || [ "$cycles" -lt "$best" ] && { best=$cycles; pick=$ways; }
done; ways=$pick; echo "  -> keep $([ $ways = 1 ] && echo direct-mapped || echo 2-way)"

header "4. BTB size (BHT fixed from steps 1-3)"
best=; for btb in 1 2 3 4 5 6; do
    run btb_size "$((1 << btb)) entries"
    [ -z "$best" ] || [ "$cycles" -lt "$best" ] && { best=$cycles; pick=$btb; }
done; btb=$pick; echo "  -> keep $((1 << btb)) entries"

echo
echo "Chosen: BHT $((1 << bht)) entries, $([ $ways = 1 ] && echo direct-mapped || echo 2-way), $ctr-bit counters; BTB $((1 << btb)) entries"
echo "Results: $CSV"
