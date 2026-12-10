# launch.sh: how a Flow run is launched.  Sourced by the scripts, never run.
#
#   fit_launch     choose the launch for this machine: sets NPROCS, THREADS and PIN (and an empty MPI_ARGS
#                  for an mpirun that is not Open MPI), and LAUNCH_NOTE when it is not the launch of the
#                  paper.  What is set already (NPROCS, THREADS, PIN, MPI_ARGS) is kept.
#   launch_flags   print the mpirun flags of NPROCS, THREADS, PIN and MPI_ARGS
#   deck_field     read bench/decks.txt (or DECKS_TABLE)
#
# The launch of the paper: 32 MPI ranks x 2 threads, pinned: every rank on cores of its own, the same
# number of ranks on every NUMA node (Open MPI: --map-by ppr:<ranks per node>:numa:PE=<threads>
# --bind-to core), OpenMP threads on those cores (OMP_PLACES=cores, OMP_PROC_BIND=close).  Where that does
# not fit:
#   - 32 ranks unpinned (--bind-to none), if the machine has 32 x 2 cores but they do not split evenly over
#     its NUMA nodes, or if mpirun is not Open MPI (then without flags: the binding flags are Open MPI's);
#   - fewer ranks, if it has fewer than 32 x 2 cores: as many as fit, pinned where possible;
#   - one serial process, without mpirun, if there is no mpirun.
# No lscpu (macOS; Open MPI cannot bind there): unpinned, as many ranks as the physical cores hold.
# PIN: 1 = pinned, 0 = unpinned.  MPI_ARGS: mpirun flags that replace the ones PIN gives.
# Works with bash 3.2 (macOS) and later.

PAPER_RANKS=32

is_open_mpi() { mpirun --version 2>&1 | grep -q 'Open MPI'; }

# numa_layout: sets NUMA_NODES and NUMA_CORES (physical cores of the smallest NUMA node) from lscpu
numa_layout() {
    NUMA_NODES=$(lscpu -p=NODE | grep -v '^#' | sort -u | grep -c .)
    NUMA_CORES=$(lscpu -p=CORE,NODE | grep -v '^#' | sort -u |
                 awk -F, '{c[$2]++} END {m = 0; for (n in c) if (m == 0 || c[n] < m) m = c[n]; print m + 0}')
}

# pin_fits <ranks>: these ranks x THREADS can be pinned on this machine
pin_fits() {
    command -v lscpu >/dev/null 2>&1 && command -v mpirun >/dev/null 2>&1 && is_open_mpi || return 1
    numa_layout
    (( NUMA_NODES >= 1 && $1 % NUMA_NODES == 0 && $1 / NUMA_NODES * THREADS <= NUMA_CORES ))
}

fit_launch() {
    local cores per given_ranks=${NPROCS:-} given_pin=${PIN:-}
    LAUNCH_NOTE=
    THREADS=${THREADS:-2}
    if [[ -n "${MPI_ARGS+x}" ]]; then   # the caller's own mpirun flags: nothing to choose
        NPROCS=${NPROCS:-$PAPER_RANKS}; PIN=${PIN:-0}
        return 0
    fi
    if ! command -v mpirun >/dev/null 2>&1; then
        if [[ -n "$given_ranks" && "$given_ranks" != 1 ]]; then
            echo "ERROR: $given_ranks ranks asked for, but there is no mpirun on this system" >&2; return 1
        fi
        NPROCS=1; PIN=0
        LAUNCH_NOTE="no mpirun: one serial Flow process per run"
        return 0
    fi
    is_open_mpi || MPI_ARGS=            # no launch flags for another mpirun
    if [[ -n "$given_ranks" ]]; then    # the caller's rank count: pinned where that fits, unless PIN says no
        if [[ "$given_pin" == 0 || "$given_ranks" == 1 ]]; then PIN=0
        elif pin_fits "$NPROCS"; then PIN=1
        elif [[ "$given_pin" == 1 ]]; then
            echo "ERROR: PIN=1, but $NPROCS ranks x $THREADS threads cannot be pinned here (needs lscpu, Open MPI, and the same number of ranks on every NUMA node): set PIN=0, NPROCS or MPI_ARGS" >&2
            return 1
        else
            PIN=0; LAUNCH_NOTE="$NPROCS ranks x $THREADS threads cannot be pinned on this machine: unpinned launch"
        fi
        return 0
    fi
    if command -v lscpu >/dev/null 2>&1; then
        numa_layout
        cores=$(lscpu -p=CORE | grep -v '^#' | sort -u | grep -c .)
    else                                # macOS, or a Linux without lscpu
        NUMA_NODES=0; NUMA_CORES=0
        cores=$(sysctl -n hw.physicalcpu 2>/dev/null || nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)
        LAUNCH_NOTE="no lscpu on this system ($(uname -s)): unpinned launch"
    fi
    if [[ "$given_pin" != 0 ]] && pin_fits "$PAPER_RANKS"; then
        NPROCS=$PAPER_RANKS; PIN=1      # the launch of the paper
        return 0
    fi
    if [[ "$given_pin" == 1 ]]; then
        echo "ERROR: PIN=1, but $PAPER_RANKS ranks x $THREADS threads cannot be pinned here: set NPROCS, or leave PIN out" >&2
        return 1
    fi
    if (( cores >= PAPER_RANKS * THREADS )); then
        NPROCS=$PAPER_RANKS; PIN=0
        if [[ "$given_pin" == 0 ]]; then :
        elif ! is_open_mpi; then LAUNCH_NOTE="mpirun is not Open MPI: unpinned launch (no binding flags)"
        elif [[ -z "$LAUNCH_NOTE" ]]; then
            LAUNCH_NOTE="$PAPER_RANKS ranks x $THREADS threads do not split evenly over the $NUMA_NODES NUMA nodes ($NUMA_CORES cores each): $PAPER_RANKS ranks unpinned"
        fi
        return 0
    fi
    # fewer cores than the launch of the paper needs: as many ranks as fit
    per=0
    if (( NUMA_NODES >= 1 && NUMA_CORES >= THREADS )); then
        per=$(( NUMA_CORES / THREADS ))
        (( per > PAPER_RANKS / NUMA_NODES )) && per=$(( PAPER_RANKS / NUMA_NODES ))
    fi
    if [[ "$given_pin" != 0 ]] && (( per >= 1 )) && pin_fits $(( NUMA_NODES * per )); then
        NPROCS=$(( NUMA_NODES * per )); PIN=1
    else
        NPROCS=$(( cores / THREADS )); (( NPROCS < 1 )) && NPROCS=1
        (( NPROCS > PAPER_RANKS )) && NPROCS=$PAPER_RANKS
        PIN=0
    fi
    LAUNCH_NOTE="${LAUNCH_NOTE:+$LAUNCH_NOTE; }this machine has fewer cores ($cores) than $PAPER_RANKS ranks x $THREADS threads need: $NPROCS rank$( (( NPROCS > 1 )) && echo s) x $THREADS threads, $( [[ "$PIN" == 1 ]] && echo pinned || echo unpinned)"
    return 0
}

# say_launch <script name>: print LAUNCH_NOTE and what it means for the comparison with the paper
say_launch() {
    [[ -n "${LAUNCH_NOTE:-}" ]] || return 0
    echo "$1: $LAUNCH_NOTE."
    if (( NPROCS == PAPER_RANKS )); then
        echo "  Same iteration counts as the runs of the paper ($PAPER_RANKS ranks); unpinned wall times are higher and vary more between runs."
    else
        echo "  Iteration counts at $NPROCS rank$( (( NPROCS > 1 )) && echo s) differ from the runs of the paper ($PAPER_RANKS ranks); every arm is compared with Flow's default of this launch."
    fi
}

launch_flags() {
    if [[ -n "${MPI_ARGS+x}" ]]; then echo "$MPI_ARGS"; return 0; fi
    if [[ "${PIN:-0}" != 1 ]]; then echo "--bind-to none"; return 0; fi
    if ! command -v lscpu >/dev/null 2>&1; then
        echo "PIN=1: no lscpu on this system (the pinned launch is for Linux): set PIN=0 or MPI_ARGS" >&2
        return 1
    fi
    numa_layout
    if (( NUMA_NODES < 1 || NPROCS % NUMA_NODES != 0 )); then
        echo "PIN=1: $NPROCS ranks do not divide evenly over $NUMA_NODES NUMA nodes (set NPROCS, MPI_ARGS or PIN=0)" >&2
        return 1
    fi
    if (( NPROCS / NUMA_NODES * THREADS > NUMA_CORES )); then
        echo "PIN=1: $(( NPROCS / NUMA_NODES )) ranks x $THREADS threads do not fit the $NUMA_CORES cores of a NUMA node (set NPROCS, THREADS, MPI_ARGS or PIN=0)" >&2
        return 1
    fi
    echo "--map-by ppr:$(( NPROCS / NUMA_NODES )):numa:PE=$THREADS --bind-to core --report-bindings"
}

# deck_field <key> <column>: a column of the deck's line in the decks table (1 = key, 2 = name, 3 = model
# set trained without it, 4 = deck file, 5 = run cap, 6 = Flow options); nothing if the key is not there
deck_field() {
    awk -F'|' -v k="$1" -v c="$2" '
        /^[ \t]*(#|$)/ { next }
        { key = $1; gsub(/^[ \t]+|[ \t]+$/, "", key) }
        key == k { v = $c; gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit }' "${DECKS_TABLE:-$BENCH_DIR/decks.txt}"
}
deck_keys() {
    awk -F'|' '/^[ \t]*(#|$)/ { next } { key = $1; gsub(/^[ \t]+|[ \t]+$/, "", key); print key }' "${DECKS_TABLE:-$BENCH_DIR/decks.txt}"
}
