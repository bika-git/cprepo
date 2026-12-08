#!/usr/bin/env bash
# compare_counts.sh REFERENCE_SUMMARY NEW_SUMMARY: the runs whose exit code or iteration counts differ
# (Newton, linear, give-ups, AMG picks changed, failed linear / Newton attempts, solves ended), and the
# runs that are in only one of the two.  summary.txt = "run_lodo.sh summary" of a campaign folder.
set -u
[[ $# -eq 2 && -f "$1" && -f "$2" ]] || { echo "usage: $0 REFERENCE_SUMMARY NEW_SUMMARY" >&2; exit 2; }
counts() { awk '$2 == "exit" { print $1, $3, $5, $7, $13, $16, $19, $21, $26 }' "$1" | sort -k1,1; }
ref=$(mktemp) new=$(mktemp); trap 'rm -f "$ref" "$new"' EXIT
counts "$1" >"$ref"; counts "$2" >"$new"
echo "columns: run, exit, Newton, linear, give-ups, AMG changed, failed linear, failed Newton, solves ended"
join "$ref" "$new" | awk '{ n++; a = $2; b = $10; for (i = 3; i <= 9; i++) { a = a " " $i; b = b " " $(i + 8) }
                            if (a != b) { d++; print "DIFFERS  " $1 ": reference " a " | new " b } }
                          END { printf "%d runs in both, %d differ\n", n, d + 0 }'
join -v1 "$ref" "$new" | awk '{ print "only in the reference: " $1 }'
join -v2 "$ref" "$new" | awk '{ print "only in the new run:   " $1 }'
