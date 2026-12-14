#!/usr/bin/env bash
# run_neural_cpr.sh: one Flow run on a deck of your own with the neural models of this repository.
#
#   ./tools/run_neural_cpr.sh --deck CASE.DATA                      Neural, tuned fallback: the default arm
#   ./tools/run_neural_cpr.sh --deck CASE.DATA --arm pure_neural
#   ./tools/run_neural_cpr.sh --deck CASE.DATA --arm default        Flow's default, for comparison
#   ./tools/run_neural_cpr.sh --deck CASE.DATA --np 8 -- --enable-tuning=true
#
# compare_neural_cpr.sh runs Flow's default and every arm on the deck and prints the comparison.
# The run itself is bench/run_one.sh (the arms, their model files, Flow's settings).
set -u
R=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BENCH_DIR=$R/bench
. "$BENCH_DIR/launch.sh"
. "$BENCH_DIR/own_deck.sh"

usage() {
    cat <<'EOF'
Usage: tools/run_neural_cpr.sh --deck CASE.DATA [options] [-- FLOW_OPTIONS...]

One Flow run on your deck with the neural models of this repository.  Your deck is in no training set:
the models are used on it as on an unseen deck.

  --deck PATH         the deck
  --arm NAME          what runs (default: neural_choice)
                        neural_choice  neural AMG model with a tuned fallback
                                       + three-of-three neural abort model
                        neural_choice_default_fallback
                                       the same, except that on a system unlike the training decks
                                       it always takes Flow's default setting
                        pure_neural    Seed 0 neural AMG model + three-of-three neural abort model
                        amg            neural AMG model alone
                        abort          neural abort model alone
                        default        Flow's default: the neural code switched off
  --set NAME          model set (default: all5 = trained on Norne, SPE9, SPE11A, SPE11B and Smeaheia)
  --seed N            seed of the arms amg and abort: 0 (default), 1 or 2
  --amg-model FILE    a neural AMG model file of your own    } in place of --arm;
  --abort-model FILE  a neural abort model file of your own  } one of them or both
  --flow PATH         Flow binary (default: build/opm-simulators/bin/flow)
  --out DIR           output folder (default: tmp/neural_cpr_runs/<deck>_<time>)
  --np N              MPI ranks        } default: 32 ranks x 2 threads, pinned, where the machine
  --threads N         threads per rank } has room for it; otherwise what fits (bench/launch.sh)
  --mpi-args "ARGS"   mpirun flags, in place of the ones the script chooses
  -h, --help          this text

Everything after "--" is added to Flow's command line.
The neural AMG model picks the prolongation damping and the coarsening target of the pressure AMG at each
rebuild of the CPR preconditioner; the neural abort model gives up early on a time-step attempt that is
likely to be cut anyway.  Three-of-three: gives up only when all three abort seed models agree.
In the output folder: runs/<run>/ with Flow's output, flow.log, run_info.txt and env.txt.
A run that is done in the output folder is not repeated.
EOF
}

ARM=neural_choice
SET=all5
SEED=0
AMG_MODEL=
ABORT_MODEL=
while (( $# > 0 )); do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --arm|--set|--seed|--amg-model|--abort-model)
            (( $# >= 2 )) || die "$1 needs a value"
            case "$1" in --arm) ARM=$2 ;; --set) SET=$2 ;; --seed) SEED=$2 ;;
                         --amg-model) AMG_MODEL=$2 ;; --abort-model) ABORT_MODEL=$2 ;; esac
            shift 2 ;;
        --) shift; FLOW_OPTIONS="$*"; break ;;
        *) common_option "$@" || die "unknown option: $1 (--help shows the options)"; shift "$SHIFT" ;;
    esac
done
if [[ -n "$AMG_MODEL$ABORT_MODEL" ]]; then
    ARM=custom
    for f in "$AMG_MODEL" "$ABORT_MODEL"; do [[ -z "$f" || -f "$f" ]] || die "model file not found: $f"; done
    [[ -n "$AMG_MODEL" ]] && AMG_MODEL=$(abspath "$AMG_MODEL")
    [[ -n "$ABORT_MODEL" ]] && ABORT_MODEL=$(abspath "$ABORT_MODEL")
    export AMG_MODEL ABORT_MODEL
fi
a3= a4=      # the model set and the seed, for the arms that have them
case "$ARM" in
    default|custom) ;;
    amg|abort) [[ "$SEED" =~ ^[0-9]+$ ]] || die "--seed must be 0, 1 or 2"; a3=$SET; a4=$SEED ;;
    pure_neural|neural_choice|neural_choice_default_fallback) a3=$SET ;;
    *) die "unknown arm: $ARM (neural_choice, neural_choice_default_fallback, pure_neural, amg, abort, default)" ;;
esac
own_deck_setup "$R/tmp/neural_cpr_runs"
fit_launch || exit 1
export NPROCS THREADS PIN
[[ -n "${MPI_ARGS+x}" ]] && export MPI_ARGS
say_launch run_neural_cpr.sh

echo "Neural CPR run: $ARM${a3:+, model set $a3}${a4:+, seed $a4}"
echo "  deck   : $DECK${FLOW_OPTIONS:+ (Flow options: $FLOW_OPTIONS)}"
echo "  flow   : $FLOW"
echo "  launch : $( (( NPROCS > 1 )) && echo "$NPROCS ranks x $THREADS threads" || echo "1 process x $THREADS threads, without mpirun")"
echo "  output : $OUT"
"$BENCH_DIR/run_one.sh" "$DECK_KEY" "$ARM" ${a3:+"$a3"} ${a4:+"$a4"}
status=$?
if (( status == 0 )); then echo "Done. Flow's log: $OUT/runs/*/flow.log"
else echo "Flow ended with exit code $status. See flow.log under $OUT/runs/" >&2; fi
exit "$status"
