#!/usr/bin/env bash
# 2026-12-03: model runs for the paper's deck list (steps 2 and 3 of the plan).
# Same command line as bench_neural_cpr.sh: 32 ranks x 2 threads, mpirun --bind-to
# none, --threads-per-process=2, no deck-specific solver flags (SPE10 MOD02-01 gets
# the bench's --check-satfunc-consistency=false).  Binary: build/opm-simulators/bin/flow of
# setup_bench_env.sh (FLOW=<binary> overrides it).  The recorded runs used flow_rel_20261203
# (opm-simulators ce00bf81e) and, for the la arms, flow_linabort_20261204 (the code of dfe494fdd);
# dfe494fdd repeats ce00bf81e exactly while the OPM_CPR_LINABORT_* switches are unset.
#
#   ./run_models.sh <deck> <arm> <seed> [unseen]     one run
#   ./run_models.sh summary [pattern]                 table of the runs done
#
# arms (neural AMG model = models/amg/5in_6deck_rel2_p<seed+1>, with its
# after-failure rule; neural abort model = models/abort/cnv_6deck_rel2_s<seed>):
#   default    Flow's default (OPM_NEURAL_CPR_DISABLE=1); seed 1, 2, ... = repeat runs
#   abort      abort model alone, acting from the first step (= bench neural-abort)
#   abort_sw   abort model alone with OPM_CPR_ABORT_AFTER_FAILURE=1
#   pair       AMG + abort, abort acting from the first step (= bench neural-amg+abort)
#   pair_sw    AMG + abort with OPM_CPR_ABORT_AFTER_FAILURE=1
#   amg        AMG model alone (= bench neural-amg)
#   ilu0, dilu Flow's default with --linear-solver=ilu0 / dilu (no CPR); seed ignored
#   reuse3     Flow's default with --cpr-reuse-setup=3 (AMG hierarchy never rebuilt)
#   nd_*       Flow's default with one Newton damping setting changed (see arm_flags)
#   log        Flow's default with the feature log OPM_CPR_SWEEP_LOG=<run dir>/features.csv
#              (abort-model training data; must repeat the default's iterations)
#   rdoff, rd_same, rd_cut  binary flow_retry_20261203 (uncommitted switch OPM_RETRY_DAMPED_DSMAX):
#              rdoff = switch unset (must equal Flow's default); rd_same = an attempt that fails
#              at the Newton iteration limit is retried with the same step and ds-max 0.1;
#              rd_cut = Flow's usual cut, and the retry runs with ds-max 0.1
#   keepoff, keep_step, keep_its, keep_step5, keep_its5, keep_step_r3
#              binary flow_keep_20261203 (2026-12-03, uncommitted switch OPM_CPR_KEEP_PRECOND:
#              a solve may keep the preconditioner of an earlier solve).  keepoff = switch
#              unset (must repeat Flow's default); step / its = the two rules, updated
#              after a solve with more than 2 iterations and after 30 solves; the 5 arms:
#              more than 5 iterations, 100 solves; _r3 = step with --cpr-reuse-setup=3
#   cprjson, cprdilu, cprquasi  (2026-12-04, cheaper preconditioner refresh, no new code) Flow's
#              default solver given as a file (cfg/cprw_default.json, must repeat Flow's default),
#              with the DILU fine smoother in place of ILU0, with quasi-IMPES CPR weights
#   nlddoff, nldd<N>  (2026-12-04 evening, local repair check, no new code) Flow's default with its
#              local nonlinear solves (--nonlinear-solver=nldd): the first N Newton iterations of
#              a step are global, later ones first solve the subdomains that are not converged
#              (about 1000 cells each) and then do a global iteration.  nldd3 = N 3;
#              nlddoff = N 100, local solves never start (must repeat Flow's default)
#   linlog     (2026-12-04 night, linear-solve abort, no new code) Flow's default with
#              --linear-solver-verbosity=2: flow.log gets the residual of every Krylov iteration
#              of every linear solve (rank 0 prints it); must repeat the default's iterations
#   laoff, lalog, la, pair_lalog, pair_la, pair_sw_la
#              (2026-12-04 night) binary flow_linabort_20261204, uncommitted switches OPM_CPR_LINABORT_*:
#              neural abort inside the linear solve (a model ends a linear solve it expects to fail; Flow
#              then cuts the step as it does at the iteration cap).  laoff = switches unset (must repeat
#              Flow's default); lalog = Flow's default with the residual log linabort.log (must repeat
#              the default); la = Flow's default with the model; pair_lalog / pair_la / pair_sw_la = the
#              AMG + abort pair with the log / the model.  Model: linabort_20261204/models/
#              ${LA_TAG:-all}_s<seed>.model, with "unseen" no<SPE11A|SPE11B>_s<seed>.model; threshold
#              LA_THR (default 0.99)
#   ref<N>     (2026-12-04 evening) reference run for the accuracy question, results only (wall means
#              nothing): Flow's default with time steps of at most N days and no relaxed acceptance
#              (--tolerance-cnv-relaxed=0.01 --tolerance-mb-relaxed=1e-7, the strict values)
# "unseen" uses the hold-out models of the deck's family: no SPE11A for spe11a*,
# no SPE11B for spe11b* (models/holdout).
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$W/../.." && pwd)
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
M=$R/models
D=${DECKS:-$R/decks}
S=$D/spe11_decks
NP=32
export OMP_NUM_THREADS=2
for v in $(compgen -e); do
    case "$v" in OPM_NEURAL_CPR_*|OPM_CPR_*|OPM_TIMESTEP_*) unset "$v" ;; esac
done

deck_file() {
    case "$1" in
        spe11a)         echo "$D/spe11pyopm/SPE11A.DATA" ;;
        spe11b)         echo "$D/spe11b/SPE11B.DATA" ;;
        norne_msw)      echo "$D/norne/NORNE_ATW2013_1A_MSW.DATA" ;;
        smeaheia)       echo "$D/simulation_models_SMEAHEIA/Simulation_Models_SMEAHEIA/data/Gassnova_simulation_model_FF_SMEAHEIA_21.DATA" ;;
        sleipner)       echo "$D/sleipner/SLEIPNER_ORG.DATA" ;;
        spe10mod02)     echo "$D/spe10/SPE10-MOD02-01.DATA" ;;
        spe11a_r1)      echo "$S/benchmark/spe11a/r1_Cart_1cm/R1_CART_1CM.DATA" ;;
        # 2026-12-03 18:40, SPE11A on other grids (all three end at 5 h = end of injection):
        # cart5h = the collection's SPE11A deck: r2's Cartesian 1 cm grid with the training
        # deck's tables (capillary pressure capped at 2500 Pa); r1_5h = r1 (same grid,
        # uncapped capillary pressure, 0.95 bar) cut at 5 h; coarse = the 55x1x74 example deck.
        spe11a_cart5h)  echo "$S/SPE11A/SPE11A.DATA" ;;
        spe11a_r1_5h)   echo "$W/decks/spe11a_r1_5h/R1_CART_1CM_5H.DATA" ;;
        spe11a_coarse)  echo "$S/examples/spe11a/SPE11A.DATA" ;;
        spe11b_r2)      echo "$S/benchmark/spe11b/r2_cp_10mish/R2_CP_10MISH.DATA" ;;
        spe11b_r3)      echo "$S/benchmark/spe11b/r3_cp_10mish_convective/R3_CP_10MISH_CONVECTIVE.DATA" ;;
        statoil_sector) echo "$W/decks/statoil_sector/Statoil_Feasibility_sim_model_with_depletion_KROSS_INJ_SECTOR_20.DATA" ;;
        spe11b_fullcp3) echo "$S/convergence/full_cp3-z5mish-x5m/FULL_CP3-Z5MISH-X5M.DATA" ;;
        # 2026-12-05, user's choice: full_cp3 (5 m grid) cut at year 50 = end of injection
        spe11b_fullcp3_50y) echo "$W/decks/spe11b_fullcp3_50y/FULL_CP3-Z5MISH-X5M_50Y.DATA" ;;
        spe11c)         echo "$S/SPE11C/SPE11C.DATA" ;;
        *) echo "unknown deck $1" >&2; exit 1 ;;
    esac
}
# SPE10 MOD02-01: as in the bench.  SPE11A r1: with Flow's default edge weights
# (transmissibility) the partitioner leaves a rank without cells at 32 ranks and Flow
# stops; log-transmissibility weights (the deck collection's own setting) avoid it.
# This changes only the split of the cells between the ranks, and all arms get it.
deck_flags() {
    case "$1" in
        spe10mod02) echo "--check-satfunc-consistency=false" ;;
        spe11a_r1|spe11a_r1_5h|spe11a_cart5h)
                    echo "--edge-weights-method=logtrans" ;;   # the same 280x1x120 Cartesian grid
    esac
}
# SPE11C on the release needs twice the Newton iterations of master in the 1000-year
# settling period (2012 vs 1006): its runs get 3 h.
# Static test arms (2026-12-03): Flow's default with a plain single-stage
# preconditioner in place of CPR (the ceiling of a "cheap preconditioner" policy).
arm_flags() {
    case "$1" in
        ilu0) echo "--linear-solver=ilu0" ;;
        dilu) echo "--linear-solver=dilu" ;;
        reuse3|keep_step_r3) echo "--cpr-reuse-setup=3" ;;
        cprjson)  echo "--linear-solver=$W/cfg/cprw_default.json" ;;
        cprdilu)  echo "--linear-solver=$W/cfg/cprw_dilu.json" ;;
        cprquasi) echo "--linear-solver=$W/cfg/cprw_quasi.json" ;;
        # 2026-12-03 19:20, Newton damping sweep (Flow's defaults: ds-max 0.2, dp-max-rel 0.3,
        # newton-max-relax 0.5, relaxation type dampen, project-saturations false)
        nd_ds01) echo "--ds-max=0.1" ;;
        nd_dp015) echo "--dp-max-rel=0.15" ;;
        nd_relax03) echo "--newton-max-relax=0.3" ;;
        nd_sor) echo "--newton-relaxation-type=sor" ;;
        nd_ds04) echo "--ds-max=0.4" ;;
        nd_dp06) echo "--dp-max-rel=0.6" ;;
        nd_ds005) echo "--ds-max=0.05" ;;
        nd_relax01) echo "--newton-max-relax=0.1" ;;
        nd_proj) echo "--project-saturations=true" ;;   # never rebuild the AMG hierarchy (default: every 30 solves)
        linlog) echo "--linear-solver-verbosity=2" ;;
        nlddoff) echo "--nonlinear-solver=nldd --nldd-num-initial-newton-iter=100" ;;
        ref[0-9]*) echo "--solver-max-time-step-in-days=${1#ref} --tolerance-cnv-relaxed=0.01 --tolerance-mb-relaxed=1e-7" ;;
        nldd[0-9]*) echo "--nonlinear-solver=nldd --nldd-num-initial-newton-iter=${1#nldd}" ;;
    esac
}
cap_seconds() {   # cap_seconds <deck> [arm]
    # The static test arms get about twice the deck's default wall: a run slower than
    # that has answered the question.
    case "${2:-}" in keep*)   # a keep run slower than this has answered the question
        case "$1" in sleipner) echo 900 ;; *) echo 200 ;; esac; return ;;
    esac
    case "${2:-}" in ilu0|dilu|nd_*|rd*|extrap*|cpr*|nldd*)
        case "$1" in
            sleipner) echo 1500 ;; statoil_sector) echo 2100 ;;
            spe11a|spe11b) echo 400 ;; spe11b_r2|spe11b_r3) echo 900 ;; *) echo 180 ;;
        esac; return ;;
    esac
    case "$1" in spe11c) echo 10800 ;; spe11b_fullcp3|spe11b_fullcp3_50y|sleipner) echo 7200 ;; *) echo 3600 ;; esac
}

# Flow processes of any binary whose name starts with "flow" (the bench's flow,
# flow_rel_20261203 shows as flow_rel_202612).
flow_procs() { ps -eo comm= | grep -c '^flow'; }

wait_quiet() {
    local said=0
    while (( $(flow_procs) > 0 )); do
        if (( said == 0 )); then echo "  $(date +%T) waiting for another Flow run to end"; said=1; fi
        sleep 60
    done
}

run_dir() {   # run_dir <deck> <arm> <seed> [unseen]
    if [[ "$2" == default ]]; then
        # seed 0 = the deck's first default run; seed 1, 2, ... = repeat runs (wall noise)
        if [[ "${3:-0}" == 0 ]]; then echo "$W/runs/${1}_flow_default"
        else echo "$W/runs/${1}_flow_default_r${3}"; fi
    else echo "$W/runs/${1}_${2}_s${3}${4:+_unseen}"; fi
}

run() {
    local deck=$1 arm=$2 seed=$3 unseen=${4:-} dir amg abort hold= status=0
    dir=$(run_dir "$deck" "$arm" "$seed" "$unseen")
    # keep*, rd*, extrap*: builds of switches that were tried and dropped; their code is not in the
    # repository, so these arms cannot be rerun from it.
    case "$arm" in keep*) FLOW=$R/build/opm-simulators/bin/flow_keep_20261203 ;; esac
    case "$arm" in rd*) FLOW=$R/build/opm-simulators/bin/flow_retry_20261203 ;; esac
    case "$arm" in extrap*) FLOW=$R/build/opm-simulators/bin/flow_extrap_20261204 ;; esac
    case "$arm" in extrap_p|extrap_r1) FLOW=$R/build/opm-simulators/bin/flow_extrap2_20261204 ;; esac
    local la=$R/neural_models/linabort/${LA_TAG:-all}_s$seed.model
    case "$deck" in spe11a*) hold=SPE11A ;; spe11b*) hold=SPE11B ;; esac
    if [[ -n "$unseen" ]]; then
        [[ -n "$hold" ]] || { echo "no hold-out models for $deck" >&2; return 1; }
        amg=$M/holdout/amg/5in_5deck_no${hold}_rel2_p$((seed + 1)).model
        abort=$M/holdout/abort/cnv_5deck_no${hold}_rel2_s$seed.model
        la=$R/neural_models/linabort/no${hold}_s$seed.model
    else
        amg=$M/amg/5in_6deck_rel2_p$((seed + 1)).model
        abort=$M/abort/cnv_6deck_rel2_s$seed.model
    fi
    # Option 1 (2026-12-03 23:55): neural abort models trained with the four paper-deck logging runs
    # added (abort_newton/train.sh): abort10 = ten decks (deck seen), abort9 = the deck left out.
    case "$arm" in
        abort10) abort=$R/neural_models/abort/tendeck/cnv_10deck_s$seed.model ;;
        abort9)  abort=$R/neural_models/abort/tendeck/cnv_9deck_no${deck}_s$seed.model ;;
    esac
    if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then
        echo "$(basename "$dir"): done already"; return 0
    fi
    [[ "$deck" == statoil_sector ]] && { bash "$W/decks/statoil_sector/unpack.sh" "$D" || return 1; }
    wait_quiet
    # 2026-12-03 20:40: drop the page cache of our own run outputs first, so every NUMA node
    # has free memory and the ranks' memory lands next to their CPUs (evict_cache.py).
    python3 "$W/evict_cache.py" "$R/paper" >/dev/null 2>&1 || true
    mkdir -p "$dir"; rm -f "$dir/exit_code" "$dir/max_flow_procs"
    echo "load before: $(cut -d' ' -f1-3 /proc/loadavg)  start $(date '+%F %T')" >"$dir/run_info.txt"
    echo "GB free per NUMA node at start: $(for n in /sys/devices/system/node/node*/meminfo; do awk '/MemFree/ {printf "%d ", $4/1048576}' "$n"; done)" >>"$dir/run_info.txt"
    echo "deck: $(deck_file "$deck")" >>"$dir/run_info.txt"
    echo "flow: $FLOW ($(md5sum <"$FLOW" | cut -c1-32))" >>"$dir/run_info.txt"
    touch "$dir/.running"
    python3 "$W/live_tally.py" starting >/dev/null 2>&1 || true   # TALLY.md: name the run
    (   maxn=0
        while [[ -e "$dir/.running" ]]; do
            n=$(flow_procs)
            if (( n > maxn )); then maxn=$n; echo "$maxn" >"$dir/max_flow_procs"; fi
            sleep 20
        done ) &
    local watcher=$!
    (
        case "$arm" in
            default|ilu0|dilu|reuse3|nd_*|cprjson|cprdilu|cprquasi|nldd*|ref*|linlog)
                      export OPM_NEURAL_CPR_DISABLE=1 ;;
            keepoff)  export OPM_NEURAL_CPR_DISABLE=1 ;;
            laoff)    export OPM_NEURAL_CPR_DISABLE=1 ;;
            lalog)    export OPM_NEURAL_CPR_DISABLE=1 OPM_CPR_LINABORT_LOG="$dir/linabort.log" ;;
            la)       [[ -f "$la" ]] || { echo "no model $la" >&2; exit 1; }
                      export OPM_NEURAL_CPR_DISABLE=1 OPM_CPR_LINABORT_LOG="$dir/linabort.log"
                      export OPM_CPR_LINABORT_MODEL="$la" OPM_CPR_LINABORT_THRESHOLD=${LA_THR:-0.99} ;;
            pair_lalog|pair_la|pair_sw_la)
                      export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg
                      export OPM_NEURAL_CPR_MIN_GAIN=0.05 OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1
                      export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD=0.95
                      export OPM_CPR_LINABORT_LOG="$dir/linabort.log"
                      if [[ "$arm" != pair_lalog ]]; then
                          [[ -f "$la" ]] || { echo "no model $la" >&2; exit 1; }
                          export OPM_CPR_LINABORT_MODEL="$la" OPM_CPR_LINABORT_THRESHOLD=${LA_THR:-0.99}
                      fi ;;
            rdoff)    export OPM_NEURAL_CPR_DISABLE=1 ;;
            # Training data for the abort model: Flow's default solver with the feature log
            # (sweep mode keeps the static solver; OPM_NEURAL_CPR_DISABLE=1 would close the log).
            log)      rm -f "$dir/features.csv"; export OPM_CPR_SWEEP_LOG="$dir/features.csv" ;;
            rd_same)  export OPM_NEURAL_CPR_DISABLE=1 OPM_RETRY_DAMPED_DSMAX=0.1 ;;
            rd_cut)   export OPM_NEURAL_CPR_DISABLE=1 OPM_RETRY_DAMPED_DSMAX=0.1 OPM_RETRY_DAMPED_CUT=1 ;;
            # 2026-12-04 start-guess probe (binary flow_extrap_20261204): each step starts from the
            # state extrapolated from the last two accepted steps; extrapoff = switch off.
            extrapoff) export OPM_NEURAL_CPR_DISABLE=1 ;;
            extrap)   export OPM_NEURAL_CPR_DISABLE=1 OPM_EXTRAPOLATE_GUESS=1 ;;
            extrap_rs) export OPM_NEURAL_CPR_DISABLE=1 OPM_EXTRAPOLATE_GUESS=1 OPM_EXTRAPOLATE_SKIP_REPORT_START=1 ;;
            extrap_half) export OPM_NEURAL_CPR_DISABLE=1 OPM_EXTRAPOLATE_GUESS=1 OPM_EXTRAPOLATE_SCALE=0.5 ;;
            # 04:22 variant (binary flow_extrap2_20261204): never more than the last step's change;
            # extrap_p = pressure only, extrap_r1 = all variables.
            extrap_p) export OPM_NEURAL_CPR_DISABLE=1 OPM_EXTRAPOLATE_GUESS=1 OPM_EXTRAPOLATE_MAX_RATIO=1 OPM_EXTRAPOLATE_PRESSURE_ONLY=1 ;;
            extrap_r1) export OPM_NEURAL_CPR_DISABLE=1 OPM_EXTRAPOLATE_GUESS=1 OPM_EXTRAPOLATE_MAX_RATIO=1 ;;
            keep_step|keep_step_r3)
                      export OPM_NEURAL_CPR_DISABLE=1 OPM_CPR_KEEP_PRECOND=step ;;
            keep_its) export OPM_NEURAL_CPR_DISABLE=1 OPM_CPR_KEEP_PRECOND=its ;;
            keep_step5)
                      export OPM_NEURAL_CPR_DISABLE=1 OPM_CPR_KEEP_PRECOND=step
                      export OPM_CPR_KEEP_MAX_ITS=5 OPM_CPR_KEEP_MAX_AGE=100 ;;
            keep_its5)
                      export OPM_NEURAL_CPR_DISABLE=1 OPM_CPR_KEEP_PRECOND=its
                      export OPM_CPR_KEEP_MAX_ITS=5 OPM_CPR_KEEP_MAX_AGE=100 ;;
            abort|abort_sw|abort10|abort9)
                      export OPM_NEURAL_CPR_DISABLE=1
                      export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD=0.95 ;;
            pair|pair_sw)
                      export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg
                      export OPM_NEURAL_CPR_MIN_GAIN=0.05 OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1
                      export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD=0.95 ;;
            amg)      export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg
                      export OPM_NEURAL_CPR_MIN_GAIN=0.05 OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1 ;;
            *) echo "unknown arm $arm" >&2; exit 1 ;;
        esac
        if [[ "$arm" == *_sw || "$arm" == pair_sw_la ]]; then export OPM_CPR_ABORT_AFTER_FAILURE=1; fi
        env | grep -E '^(OPM_|OMP_NUM)' | sort >"$dir/env.txt"
        cd "$W" &&
        timeout --signal=TERM --kill-after=60 "$(cap_seconds "$deck" "$arm")" \
            mpirun --bind-to none -np $NP "$FLOW" --threads-per-process=2 $(deck_flags "$deck") $(arm_flags "$arm") \
                --output-dir="$dir" "$(deck_file "$deck")" >"$dir/flow.log" 2>&1
    ) || status=$?
    rm -f "$dir/.running"; wait "$watcher" 2>/dev/null
    echo "$status" >"$dir/exit_code"
    echo "end $(date '+%F %T')" >>"$dir/run_info.txt"
    summary_dir "$dir"
    python3 "$W/live_tally.py" >/dev/null 2>&1 || true            # TALLY.md: add its result
}

summary_dir() {
    local dir=$1 log prt dbg st n l su si g amgc amgn lf nf first over ls
    log=$dir/flow.log
    # The Statoil sector deck prints the end-of-run statistics only to the PRT file.
    if ! grep -q "Overall Newton Iterations" "$log" 2>/dev/null; then
        prt=$(ls "$dir"/*.PRT 2>/dev/null | head -1)
        if [[ -n "$prt" ]] && grep -q "End of simulation" "$prt"; then log=$prt; fi
    fi
    dbg=$(ls "$dir"/*.DBG 2>/dev/null | head -1)
    st=$(cat "$dir/exit_code" 2>/dev/null || echo running)
    n=$(grep "Overall Newton Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    l=$(grep "Overall Linear Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    su=$(grep "Setup time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    si=$(grep "Simulation time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    g=$(grep -c "NeuralAbortPolicy: giving up" "$dbg" 2>/dev/null)
    read -r amgc amgn < <(awk '/NeuralCprPolicy AMG decision/ { n++; if ($0 !~ /damping=1\.0+ coarsenTarget=1200 /) m++ }
                                END { print m + 0, n + 0 }' "$dbg" 2>/dev/null) || true
    lf=$(grep "Caught Exception.*Convergence failure for linear solver" "$dbg" 2>/dev/null | grep -vc "neural abort policy")
    nf=$(grep -c "Caught Exception.*Solver convergence failure" "$dbg" 2>/dev/null)
    first=$(grep -h -m1 "first linear-solver failure at day" "$dbg" 2>/dev/null | head -1 | grep -oE 'day [0-9.]+')
    over=$(cat "$dir/max_flow_procs" 2>/dev/null)
    ls=$(grep -c "NeuralLinearAbortPolicy: linear solve ended" "$dbg" 2>/dev/null)
    printf "%-34s exit %-3s Newton %6s  linear %7s  setup %6s  sim %8s  give-ups %4s  AMG changed %4s/%-4s  failed: linear %4s Newton %4s  %s  procs %s%s\n" \
        "$(basename "$dir")" "$st" "${n:--}" "${l:--}" "${su:--}" "${si:--}" "${g:--}" "${amgc:--}" "${amgn:--}" "${lf:--}" "${nf:--}" "${first:+first failure $first}" "${over:--}" \
        "$([[ "${ls:-0}" -gt 0 ]] && echo "  linear solves ended early $ls")"
}

if [[ "${1:-}" == summary ]]; then
    for d in "$W"/runs/*${2:-}*/; do [[ -d "$d" ]] && summary_dir "${d%/}"; done
    exit 0
fi
run "$@"
