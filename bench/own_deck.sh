# own_deck.sh: what run_neural_cpr.sh and compare_neural_cpr.sh share.  Sourced by them, never run.
#
#   common_option "$@"   takes one of the options both scripts have (--deck, --flow, --out, --np,
#                        --threads, --mpi-args) with its value; sets SHIFT to the number of words taken, or
#                        returns 1 for another word
#   own_deck_setup DIR   checks the deck, makes the output folder (OUT, or DIR/<deck>_<time>), and writes
#                        the deck as a one-line decks table (OUT/decks.txt, format of bench/decks.txt)
#                        with the Flow options given after "--"; sets DECK_KEY and exports what
#                        bench/run_one.sh reads
# A deck of your own is in no training set: every model is used on it as on an unseen deck.

DECK=${DECK:-}
OUT=${OUT:-}
FLOW_OPTIONS=

die() { echo "ERROR: $*" >&2; exit 1; }

common_option() {
    SHIFT=2
    case "$1" in
        --deck|--flow|--out|--np|--threads|--mpi-args)
            (( $# >= 2 )) || die "$1 needs a value" ;;
    esac
    case "$1" in
        --deck)     DECK=$2 ;;
        --flow)     FLOW=$2 ;;
        --out)      OUT=$2 ;;
        --np)       NPROCS=$2 ;;
        --threads)  THREADS=$2 ;;
        --mpi-args) MPI_ARGS=$2 ;;
        *) return 1 ;;
    esac
}

abspath() { echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }

own_deck_setup() {
    local stem
    [[ -n "$DECK" ]] || die "no deck: pass --deck CASE.DATA (--help shows the options)"
    [[ -f "$DECK" ]] || die "deck not found: $DECK"
    DECK=$(abspath "$DECK")
    [[ "$DECK" != *"|"* && "$FLOW_OPTIONS" != *"|"* ]] || die "the deck path and the Flow options must not contain '|'"
    [[ -z "${NPROCS:-}" || "$NPROCS" =~ ^[1-9][0-9]*$ ]] || die "--np must be a positive integer"
    [[ -z "${THREADS:-}" || "$THREADS" =~ ^[1-9][0-9]*$ ]] || die "--threads must be a positive integer"
    FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
    [[ -x "$FLOW" ]] || die "flow binary not found: $FLOW (run setup_bench_env.sh, or pass --flow)"
    FLOW=$(abspath "$FLOW")
    stem=$(basename "$DECK"); stem=${stem%.*}
    DECK_KEY=$(printf '%s' "$stem" | tr -c 'A-Za-z0-9_-' '_')
    if [[ -z "$OUT" ]]; then OUT=$1/${DECK_KEY}_$(date +%Y%m%d_%H%M%S); fi
    mkdir -p "$OUT" || die "cannot create $OUT"
    OUT=$(cd "$OUT" && pwd)
    echo "$DECK_KEY | $stem | - | $DECK | - | ${FLOW_OPTIONS:--}" >"$OUT/decks.txt"
    export FLOW OUT DECKS_TABLE=$OUT/decks.txt RUNS_DIR=$OUT/runs
    [[ -n "${NPROCS:-}" ]] && export NPROCS
    [[ -n "${THREADS:-}" ]] && export THREADS
    [[ -n "${MPI_ARGS+x}" ]] && export MPI_ARGS
    return 0
}
