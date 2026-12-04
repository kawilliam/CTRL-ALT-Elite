#!/bin/bash
# Report files whose line endings differ from main.
#
# The course sources are CRLF. A read-modify-write in text mode (Python's default
# open(), sed -i without care, an editor that normalises) silently turns them into
# LF, and the diff then shows every line changed: a 600-line file reads as a
# complete rewrite and nobody can review it.
#
#   ./scripts/check_eol.sh            files that differ from origin/main
#   ./scripts/check_eol.sh --fix      convert them back to the style main uses
#
# Exits non-zero when something differs, so it can gate a push.
set -u
cd "$(dirname "$0")/.." || exit 1
base=origin/main
fix=0
[ "${1:-}" = "--fix" ] && fix=1

n=0
for f in $(git diff --name-only "$base"..HEAD); do
    case "$f" in
        *.sv|*.svh|*.md|*.sh|*.py|*.ys|*.tcl|*.c|*.h|*.ld|Makefile) ;;
        *) continue ;;
    esac
    m=$(git show "$base:$f" 2>/dev/null | tr -cd '\r' | wc -c | tr -d ' ')
    h=$(git show "HEAD:$f" 2>/dev/null | tr -cd '\r' | wc -c | tr -d ' ')
    [ "$m" = "0" ] && continue                    # main was LF; nothing to preserve
    [ "$h" != "0" ] && continue                   # still CRLF; fine
    path="${f#starter_code/}"
    echo "  $path  (main has $m CR, HEAD has none)"
    n=$((n + 1))
    if [ "$fix" = "1" ]; then
        python3 - "$path" <<'PY'
import io, sys
p = sys.argv[1]
with io.open(p, "r", encoding="utf-8", newline=None) as fh:
    text = fh.read()
with io.open(p, "w", encoding="utf-8", newline="\r\n") as fh:
    fh.write(text)
print(f"    -> {p}: CRLF restored, stage and commit")
PY
    fi
done

if [ "$n" = "0" ]; then
    echo "line endings match main"
    exit 0
fi
echo "$n file(s) differ; run with --fix to convert them back"
exit 1
