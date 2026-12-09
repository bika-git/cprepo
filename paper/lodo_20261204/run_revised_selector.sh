#!/usr/bin/env bash
# run_revised_selector.sh: runs only the "Revised selector + 3/3" column of the selector table of 9 Dec
# and writes the table with the other columns as recorded (selector/README.md).
#
# Revised selector + 3/3 = arm sel_3of3 of run_lodo.sh: the neural AMG model with a learned fallback
# (neural_models/lodo/amg/learned_reliability_<set>.model) + the three-of-three neural abort model of the
# same set (neural_models/lodo/abort/cnv_lodo_<set>_unanimous.model), both from the first step.
# 11 runs, quickest deck first: the all5 models on the nine decks (seen: SPE9, Norne, SPE11A, SPE11B,
# Smeaheia; test-only: SPE10 MOD01-01, Norne MSW, SPE10 MOD02-01, Sleipner), the hold-out models on SPE11A
# (noSPE11A) and SPE11B (noSPE11B).  No other arm and no default run: about 26 min at 32 ranks x 2
# threads (Sleipner 10 min of it).
#
# Output in OUT (default runs_revised_selector_<host> here, kept out of git):
#   SELECTOR_TABLE.md   the table, also printed at the end.  Revised selector + 3/3 = these runs; Flow
#                       default, Tuned + 3/3, Grid-size guard + 3/3 and Fastest pinned seed = as recorded
#                       on cno-0008 on 9 Dec (selector/recorded_cno-0008_20261209.csv).  Below it: the
#                       new runs beside the recorded ones (wall, Newton and linear iterations, give-ups).
#   runs/ (one folder per run), summary.txt, TALLY.md, queue.log: as run_lodo_five.sh
#
# The recorded columns are pinned runs (--map-by ppr:8:numa:PE=2 --bind-to core, 32 ranks x 2 threads) on
# cno-0008, and the change of the new column is taken against the recorded Flow default: it compares only
# with the same launch on that machine with no other load.  Elsewhere the iteration counts still compare;
# for walls from one machine run the columns together:
#   ARMS="tuned_3of3 guard_3of3 sel_3of3" ./run_lodo_selector.sh     (36 runs + Flow's default)
#
# Usage (settings as run_lodo_five.sh: FLOW, DECKS, NPROCS, THREADS, PIN, MPI_ARGS, OUT, FLOW_LOCK):
#   ./run_revised_selector.sh                                the 11 runs, then the table
#   DECK_LIST="spe9 spe11a" ./run_revised_selector.sh        some decks (the other rows: "not run yet")
#   DRY_RUN=1 ./run_revised_selector.sh                      print the plan only
#   nohup ./run_revised_selector.sh > revised.out 2>&1 &     detached
# A rerun skips the runs that are done; for new runs remove OUT or name another one.  A file STOP in OUT
# ends it before the next run.  The table alone, at any time:
#   python3 selector/table.py --keep-recorded OUT     (--recorded: the recorded table, no runs needed)
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARMS=sel_3of3 DEFAULT_RUNS=0 KEEP_RECORDED=1
export OUT=${OUT:-$W/runs_revised_selector_$(hostname -s)}
"$W/run_lodo_five.sh" "$@"
status=$?
if [[ "${DRY_RUN:-0}" == 1 || ! -d "$OUT/runs" ]]; then exit $status; fi
python3 "$W/selector/table.py" --keep-recorded "$OUT" >"$OUT/SELECTOR_TABLE.md.new" &&
    mv "$OUT/SELECTOR_TABLE.md.new" "$OUT/SELECTOR_TABLE.md" && { echo; cat "$OUT/SELECTOR_TABLE.md"; }
exit $status
