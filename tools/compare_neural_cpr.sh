#!/usr/bin/env bash
# compare_neural_cpr.sh: Flow's default against the neural models on a deck of your own.
#
#   ./tools/compare_neural_cpr.sh --deck CASE.DATA
#   ./tools/compare_neural_cpr.sh --deck CASE.DATA --seeds "0 1 2" --default-runs 3     as the table of the paper
#   ./tools/compare_neural_cpr.sh --deck CASE.DATA --arms "neural_choice" --np 8
#
# Runs Flow's default and the arms of bench_neural_cpr_table.sh on the deck, one after the other, and
# prints the table row of the deck and every run with its iteration counts.  The runs are those of
# bench/run_all.sh with the deck as a one-line decks table; run_neural_cpr.sh makes a single run.
set -u
R=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BENCH_DIR=$R/bench
. "$BENCH_DIR/own_deck.sh"

usage() {
    cat <<'EOF2'
Usage: tools/compare_neural_cpr.sh --deck CASE.DATA [options] [-- FLOW_OPTIONS...]

Flow's default against the neural models of this repository on your deck: the runs one after the other,
then the comparison (change of the wall time and of the Newton iterations against Flow's default, and
every run with its iteration counts).  Your deck is in no training set: the models (set all5, trained on
Norne, SPE9, SPE11A, SPE11B and Smeaheia) are used on it as on an unseen deck.

  --deck PATH         the deck
  --arms "LIST"       arms to run (default: all five,
                      "amg abort pure_neural neural_choice neural_choice_default_fallback")
                        amg            neural AMG model alone, per seed
                        abort          neural abort model alone, per seed
                        pure_neural    Seed 0 neural AMG model + three-of-three neural abort model
                        neural_choice  neural AMG model with a learned fallback
                                       + three-of-three neural abort model
                        neural_choice_default_fallback
                                       the same, except that on a system unlike the training decks
                                       it always takes Flow's default setting
  --seeds "LIST"      seeds of amg and abort (default: "0"; the table of the paper: "0 1 2")
  --default-runs N    runs of Flow's default (default: 1; the table of the paper: 3)
  --flow PATH         Flow binary (default: build/opm-simulators/bin/flow)
  --out DIR           output folder (default: tmp/compare_neural_cpr/<deck>_<time>)
  --np N              MPI ranks        } default: 32 ranks x 2 threads, pinned, where the machine
  --threads N         threads per rank } has room for it; otherwise what fits (bench/launch.sh)
  --mpi-args "ARGS"   mpirun flags, in place of the ones the script chooses
  --dry-run           check everything, print the plan, run nothing
  -h, --help          this text

Everything after "--" is added to Flow's command line, in every run.
With the defaults: 6 runs.  The same output folder again (--out) skips the runs that are done, so seeds
and default runs can be added later.  In the output folder: TABLE.md (what is printed at the end), runs/.
Wall times compare only between runs on a machine that is otherwise idle.
EOF2
}

ARMS=${ARMS:-amg abort pure_neural neural_choice neural_choice_default_fallback}
SEEDS=${SEEDS:-0}
DEFAULT_RUNS=${DEFAULT_RUNS:-1}
DRY_RUN=${DRY_RUN:-0}
while (( $# > 0 )); do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --dry-run) DRY_RUN=1; shift ;;
        --arms|--seeds|--default-runs)
            (( $# >= 2 )) || die "$1 needs a value"
            case "$1" in --arms) ARMS=$2 ;; --seeds) SEEDS=$2 ;; --default-runs) DEFAULT_RUNS=$2 ;; esac
            shift 2 ;;
        --) shift; FLOW_OPTIONS="$*"; break ;;
        *) common_option "$@" || die "unknown option: $1 (--help shows the options)"; shift "$SHIFT" ;;
    esac
done
own_deck_setup "$R/tmp/compare_neural_cpr"
export ARMS SEEDS DEFAULT_RUNS DRY_RUN DECK_LIST=$DECK_KEY PRINT_ALL=1
exec "$BENCH_DIR/run_all.sh"
