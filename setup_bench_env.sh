#!/usr/bin/env bash
# setup_bench_env.sh — clone and build everything needed to run bench_neural_cpr_table.sh,
# tools/run_neural_cpr.sh and tools/compare_neural_cpr.sh: Flow with the neural CPR code, and the decks.
# (tools/train_neural_cpr.sh needs none of it: only python3 with numpy and scipy.)
#
# Prerequisites: cmake, make, MPI (OpenMPI or MPICH), Python 3, git
#
# Usage (fresh machine):
#   git clone -b neural-cpr-paper-v1 https://github.com/bika-git/cprepo.git
#   cd cprepo
#   bash setup_bench_env.sh
#
# Every module is pinned to an exact commit (see "configurable" below).  On a
# rerun, a clean checkout on another branch (or a detached HEAD) is first
# switched to the expected branch, and a clean checkout behind its pin is
# fast-forwarded to it; a checkout with local changes to tracked files, or
# ahead of / diverged from its pin, stops the script with an error.  A checkout
# that is already at its pin needs no network.  Builds are incremental.
#
# Environment overrides:
#   NJOBS=N              parallel build jobs (default: nproc)
#   CLEAN_BUILD=1        delete build/ and rebuild the OPM stack from scratch
#   OPM_COMMON_COMMIT=, OPM_GRID_COMMIT=, OPM_SIM_COMMIT=, DECKS_COMMIT=
#                        an empty value follows the branch tip instead of the pin
#   SETUP_ALLOW_UNPINNED=1   build checkouts that fail the checks above anyway
#                        (on purpose; they are then recorded as such)
#   ZOLTAN_INCLUDE_DIR, ZOLTAN_LIBRARY   Zoltan location (default: Ubuntu's
#                        libtrilinos-zoltan-dev paths)
#   BLAS_VENDOR=NAME     the BLAS and LAPACK that CMake links (its BLA_VENDOR,
#                        e.g. Generic, OpenBLAS); an empty value keeps CMake's
#                        own search.  Default on Linux: Generic where that is
#                        OpenBLAS, see "BLAS and LAPACK" below
#   LIBTORCH_PREFIX      optional, not needed by the neural CPR policies
#
# What this does:
#   1. Clones the Dune modules (DUNE_VERSION, v2.11.0), opm-common and opm-grid
#      (upstream OPM, OPM_RELEASE = release/2026.10), opm-simulators (bika-git, neural-cpr-paper-v1
#      = lodo-7arms = neural-cpr-cnv-2026.10 at dfe494fdd, based on the 2026.10 final release) and the decks (bika-git/decks:
#      Norne, SPE9, SPE11A/B, SPE10, Drogon, Smeaheia, Sleipner and the spe11_decks
#      collection), and unpacks Sleipner's gzipped grid file
#   2. Builds the Dune modules via dunecontrol
#   3. Builds opm-common → opm-grid → opm-simulators (flow)
#   4. Writes build/BUILD_COMMITS.txt: the commit of every module built and of the
#      decks, the compiler, the MPI, the BLAS and the checksum of the flow binary.
#
# After completion:
#   build/opm-simulators/bin/flow          — flow simulator
#   build/BUILD_COMMITS.txt                — what was built
#   decks/{norne,spe9,spe11pyopm,...}/     — reservoir decks
#
# The neural AMG and neural abort models are not built here: they are in the
# repository, in models/ (models/README.md).

set -euo pipefail

CURRENT_DIRECTORY="$PWD"
export CURRENT_DIRECTORY

# ── configurable ──────────────────────────────────────────────────────────────
# Portable CPU count: nproc on Linux, sysctl on macOS
if [[ "$(uname -s)" == "Darwin" ]]; then
    _nproc=$(sysctl -n hw.logicalcpu 2>/dev/null || echo 4)
else
    _nproc=$(nproc 2>/dev/null || echo 4)
fi
NJOBS=${NJOBS:-$_nproc}
CLEAN_BUILD=${CLEAN_BUILD:-0}
# Not needed by the neural CPR policies (they use opm-common's ML::NNModel);
# CMake skips the prefix if the path does not exist.
LIBTORCH_PREFIX=${LIBTORCH_PREFIX:-}
DUNE_VERSION=v2.11.0
# opm-common and opm-grid branch; neural-cpr-cnv-2026.10 is based on the final
# 2026.10 release of this branch.
OPM_RELEASE=release/2026.10
# Exact commits of the OPM 2026.10 final release ("202610-final" merges of
# 2026-11-23) that neural-cpr-cnv-2026.10 was built and tested with.  The
# earlier neural branches used the 2026-10-08 commits b90f7aebf (opm-common) and
# fa8b05067 (opm-grid).  Set OPM_COMMON_COMMIT= OPM_GRID_COMMIT= to follow the branch.
OPM_COMMON_COMMIT=${OPM_COMMON_COMMIT-f1caa59f177c50edc7ff75421c6e089822ebefa9}
OPM_GRID_COMMIT=${OPM_GRID_COMMIT-c948fced251327be37c69a15263cb25ce1efa3b5}
# neural-cpr-paper-v1 of bika-git/opm-simulators, named like this branch: the same commit as its
# lodo-7arms and neural-cpr-cnv-2026.10 (dfe494fdd)
OPM_SIM_BRANCH=neural-cpr-paper-v1
# opm-simulators: the commit of the published results (497afcc63989) plus the
# switch OPM_CPR_ABORT_AFTER_FAILURE (ce00bf81e) and the neural abort inside the
# linear solve of the paper campaign (dfe494fdd, switches OPM_CPR_LINABORT_*);
# neither changes anything unless its switches are set.
OPM_SIM_COMMIT=${OPM_SIM_COMMIT-dfe494fdd30a06c7d72010a6138bf262dde4d53b}
DECKS_BRANCH=neural-cpr-control
# Decks: the commit of the published results (a140f1c974f9) plus sleipner/.
DECKS_COMMIT=${DECKS_COMMIT-4c41a055554a51e7d9a31b8087334a9bb0ce1eac}
SETUP_ALLOW_UNPINNED=${SETUP_ALLOW_UNPINNED:-0}

# BLAS and LAPACK.  Left to its own search, CMake links the first BLAS it finds,
# and on a machine with ATLAS installed that is ATLAS.  Flow's iteration counts
# depend on the BLAS (the direct solvers of the AMG coarse level and of the wells
# call it): the default run of SPE10 MOD02-01 takes 313 Newton iterations with
# OpenBLAS and 319 with ATLAS.  The published results were computed with the
# generic libblas/liblapack, which were OpenBLAS on that machine.  So on a Linux
# machine where the generic libraries are OpenBLAS too, the build asks CMake for
# them.  On every other machine it keeps CMake's own search, as before.
# BUILD_COMMITS.txt names the BLAS that flow loads.
#   BLAS_VENDOR=NAME   use this CMake BLA_VENDOR without testing it first
#   BLAS_VENDOR=       keep CMake's own search

# loaded_blas PROGRAM: the BLAS libraries that PROGRAM loads, "name -> file", in
# the order the loader searches them (the first one that has a routine provides it)
loaded_blas() {
    local name path sep=""
    while read -r name path; do
        printf '%s%s -> %s' "$sep" "$name" "$(readlink -f "$path" 2>/dev/null || echo "$path")"
        sep=", "
    done < <(ldd "$1" 2>/dev/null | awk '$1 ~ /blas|atlas|mkl|blis/ && $3 ~ /^\// { print $1, $3 }')
}

# generic_blas_is_openblas: does CMake find a generic BLAS and LAPACK on this
# machine, and does a program linked with them load OpenBLAS?  The test program
# is built in build/ and only inspected, never run.
generic_blas_is_openblas() {
    local dir blas=""
    mkdir -p "$CURRENT_DIRECTORY/build" 2>/dev/null || return 1
    dir=$(mktemp -d "$CURRENT_DIRECTORY/build/blas_probe.XXXXXX" 2>/dev/null) || return 1
    cat > "$dir/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.16)
project(blas_probe C CXX)
find_package(BLAS REQUIRED)
find_package(LAPACK REQUIRED)
add_executable(blas_probe blas_probe.c)
target_link_libraries(blas_probe ${LAPACK_LIBRARIES} ${BLAS_LIBRARIES})
EOF
    cat > "$dir/blas_probe.c" <<'EOF'
void dgemm_(void);
void dgetrf_(void);
int main(int argc, char **argv)
{
    (void)argv;
    if (argc > 99) { dgemm_(); dgetrf_(); }
    return 0;
}
EOF
    if ( mkdir "$dir/build" && cd "$dir/build" && cmake -DBLA_VENDOR=Generic .. && cmake --build . ) >/dev/null 2>&1; then
        blas=$(loaded_blas "$dir/build/blas_probe")
    fi
    rm -rf "$dir"
    [[ "${blas%%,*}" == *openblas* ]]
}

DUNE_PREFIX_PATH="\
$CURRENT_DIRECTORY/dune-common/build-cmake;\
$CURRENT_DIRECTORY/dune-geometry/build-cmake;\
$CURRENT_DIRECTORY/dune-grid/build-cmake;\
$CURRENT_DIRECTORY/dune-istl/build-cmake"

# ── Platform-specific defaults ────────────────────────────────────────────────
if [[ "$(uname -s)" == "Darwin" ]]; then
    # macOS: prefer Homebrew.  Detect prefix (Apple Silicon /opt/homebrew, Intel /usr/local).
    _brew_prefix=$(brew --prefix 2>/dev/null || echo /opt/homebrew)
    # Trilinos/Zoltan: brew install trilinos
    ZOLTAN_INCLUDE_DIR=${ZOLTAN_INCLUDE_DIR:-$_brew_prefix/include}
    _zoltan_lib=$_brew_prefix/lib/libtrilinos_zoltan.dylib
    # Older Homebrew trilinos installs the lib as libtrilinos_zoltan.dylib;
    # fall back to the versioned name if needed.
    if [[ ! -f "$_zoltan_lib" ]]; then
        _zoltan_lib=$(ls "$_brew_prefix/lib/libtrilinos_zoltan"*.dylib 2>/dev/null | head -1 || echo "$_zoltan_lib")
    fi
    ZOLTAN_LIBRARY=${ZOLTAN_LIBRARY:-$_zoltan_lib}
    # Extra CMake prefix path so find_package locates Homebrew MPI, Boost, etc.
    HOMEBREW_PREFIX_PATH=${HOMEBREW_PREFIX_PATH:-$_brew_prefix}
else
    # Linux: Ubuntu/Debian defaults
    ZOLTAN_INCLUDE_DIR=${ZOLTAN_INCLUDE_DIR:-/usr/include/trilinos}
    ZOLTAN_LIBRARY=${ZOLTAN_LIBRARY:-/usr/lib/x86_64-linux-gnu/libtrilinos_zoltan.so}
    HOMEBREW_PREFIX_PATH=${HOMEBREW_PREFIX_PATH:-}
fi

OPM_PREFIX_PATH="\
$DUNE_PREFIX_PATH;\
${LIBTORCH_PREFIX:+$LIBTORCH_PREFIX;}\
${HOMEBREW_PREFIX_PATH:+$HOMEBREW_PREFIX_PATH;}\
$CURRENT_DIRECTORY/build/opm-common;\
$CURRENT_DIRECTORY/build/opm-grid"

# ── 1. Clone repos ────────────────────────────────────────────────────────────

echo "========================================"
echo "  Step 1 — clone repositories"
echo "========================================"

# clone_repo DIR URL REF [COMMIT]: make DIR a checkout of REF (a branch or a
# tag) at COMMIT (default: the tag's commit, or the tip of the branch on origin).
#   missing                                  clone REF, then reset to COMMIT
#   at COMMIT                                nothing to do
#   clean, on REF, behind COMMIT             fast-forward to COMMIT
#   local changes to tracked files, another branch, or COMMIT not a
#   fast-forward (ahead or diverged)         error; SETUP_ALLOW_UNPINNED=1
#                                            builds it as it is, with a warning
clone_repo() {
    local name=$1 dir=$CURRENT_DIRECTORY/$1 url=$2 ref=$3 commit=${4:-}
    if [[ ! -d "$dir" ]]; then
        git -c advice.detachedHead=false clone --branch "$ref" "$url" "$dir"
        if [[ -n "$commit" ]]; then
            git -C "$dir" reset --hard "$commit"
        fi
        return 0
    fi
    local is_tag=0 target="" head current problem=""
    if git -C "$dir" show-ref --verify --quiet "refs/tags/$ref"; then
        is_tag=1
        target=${commit:-$(git -C "$dir" rev-parse "refs/tags/$ref^{commit}")}
    elif [[ -n "$commit" ]]; then
        # Pinned: the network is needed only if the checkout does not have the commit yet.
        target=$commit
        if ! git -C "$dir" cat-file -e "$commit^{commit}" 2>/dev/null; then
            git -C "$dir" fetch --quiet origin "$ref" 2>/dev/null || true
        fi
    elif git -C "$dir" fetch --quiet origin "$ref" 2>/dev/null; then
        # Not pinned: follow the tip of the branch on origin.
        target=$(git -C "$dir" rev-parse FETCH_HEAD)
    else
        echo "  WARNING: $name: could not fetch $ref from origin; using the local origin/$ref"
        target=$(git -C "$dir" rev-parse --verify --quiet "refs/remotes/origin/$ref" || true)
    fi
    if [[ -z "$target" ]] || ! git -C "$dir" cat-file -e "$target^{commit}" 2>/dev/null; then
        problem="does not have the commit to build (${target:-tip of $ref}), and it could not be fetched"
    fi
    head=$(git -C "$dir" rev-parse HEAD)
    current=$(git -C "$dir" branch --show-current)
    if [[ -z "$problem" && -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]]; then
        problem="has local changes to tracked files"
    fi
    if [[ -z "$problem" && $is_tag == 0 && "$current" != "$ref" ]]; then
        # A clean checkout on another branch (or a detached HEAD) is switched to the expected branch;
        # the commits of the branch it leaves stay on that branch.
        if git -C "$dir" show-ref --verify --quiet "refs/heads/$ref"; then
            git -C "$dir" checkout --quiet "$ref" \
                || problem="is on '${current:-a detached HEAD}' and could not switch to branch $ref"
        else
            if git -C "$dir" checkout --quiet -b "$ref" "$target"; then
                git -C "$dir" branch --quiet --set-upstream-to="origin/$ref" "$ref" 2>/dev/null || true
            else
                problem="is on '${current:-a detached HEAD}' and could not create branch $ref"
            fi
        fi
        if [[ -z "$problem" ]]; then
            echo "  $name switched from '${current:-a detached HEAD}' to branch $ref"
            head=$(git -C "$dir" rev-parse HEAD)
        fi
    fi
    if [[ -z "$problem" ]]; then
        if [[ "$head" == "$(git -C "$dir" rev-parse "$target^{commit}")" ]]; then
            echo "  $name at $ref ${head:0:12}"
            return 0
        fi
        if (( is_tag == 0 )) && git -C "$dir" merge-base --is-ancestor "$head" "$target"; then
            git -C "$dir" merge --ff-only --quiet "$target"
            echo "  $name fast-forwarded on $ref: ${head:0:12} -> ${target:0:12}"
            return 0
        fi
        if (( is_tag == 1 )); then
            problem="is at ${head:0:12}, not at $ref (${target:0:12})"
        else
            problem="is at ${head:0:12}, which is not behind the pinned ${target:0:12} (ahead or diverged)"
        fi
    fi
    if [[ "$SETUP_ALLOW_UNPINNED" == 1 ]]; then
        echo "  WARNING: $name $problem; building it as it is (SETUP_ALLOW_UNPINNED=1)"
        return 0
    fi
    echo "ERROR: $name $problem." >&2
    echo "  Bring $dir to $ref${target:+ at ${target:0:12}} (commit or stash local work first)," >&2
    echo "  or rerun with SETUP_ALLOW_UNPINNED=1 to build it as it is." >&2
    exit 1
}

for module in common geometry grid istl; do
    clone_repo "dune-$module" "https://gitlab.dune-project.org/core/dune-$module.git" "$DUNE_VERSION"
done

# opm-common and opm-grid: upstream OPM release, no local patches needed.
clone_repo opm-common "https://github.com/OPM/opm-common.git" "$OPM_RELEASE" "$OPM_COMMON_COMMIT"
clone_repo opm-grid   "https://github.com/OPM/opm-grid.git"   "$OPM_RELEASE" "$OPM_GRID_COMMIT"

# opm-simulators: NeuralCprPolicy, neural AMG and abort policies, deck guards,
# doc/neural_cpr training scripts.
clone_repo opm-simulators "https://github.com/bika-git/opm-simulators.git" "$OPM_SIM_BRANCH" "$OPM_SIM_COMMIT"

# decks: Norne, SPE9, SPE11A/B, SPE10, Drogon, Smeaheia, Sleipner, spe11_decks
# (replaces opm-tests).
clone_repo decks "https://github.com/bika-git/decks.git" "$DECKS_BRANCH" "$DECKS_COMMIT"

# Sleipner's grid file is over GitHub's file size limit and is stored gzipped.
# Unpack it when it is missing, or older than the .gz (after a decks update).
SLEIPNER_GRID=$CURRENT_DIRECTORY/decks/sleipner/Sleipner_Reference_Model_cleaned.grdecl
if [[ "$SLEIPNER_GRID.gz" -nt "$SLEIPNER_GRID" ]]; then
    echo "  unpacking decks/sleipner/Sleipner_Reference_Model_cleaned.grdecl.gz"
    gzip -dc "$SLEIPNER_GRID.gz" > "$SLEIPNER_GRID.part"
    mv "$SLEIPNER_GRID.part" "$SLEIPNER_GRID"
fi

for f in "$ZOLTAN_INCLUDE_DIR/zoltan.h" "$ZOLTAN_LIBRARY"; do
    [[ -e "$f" ]] || echo "  WARNING: $f not found; set ZOLTAN_INCLUDE_DIR/ZOLTAN_LIBRARY" \
                          "(Ubuntu: apt install libtrilinos-zoltan-dev," \
                          "macOS: brew install trilinos)"
done

# ── 2. Build Dune modules via dunecontrol ─────────────────────────────────────

echo ""
echo "========================================"
echo "  Step 2 — build Dune modules ($DUNE_VERSION)"
echo "========================================"

# The BLAS and LAPACK for every configure below (see "BLAS and LAPACK" above).
# -UBLA_VENDOR drops a choice that an earlier run left in a CMake cache.
if [[ -z "${BLAS_VENDOR+set}" ]]; then
    BLAS_VENDOR=
    if [[ "$(uname -s)" == "Linux" ]]; then
        if generic_blas_is_openblas; then
            BLAS_VENDOR=Generic
        else
            echo "  NOTE: the generic libblas/liblapack of this machine are not OpenBLAS, or CMake"
            echo "        does not find them: CMake picks the BLAS by its own search, as before"
            echo "        (to get OpenBLAS on Ubuntu: apt install libopenblas-dev)"
        fi
    fi
fi
if [[ -n "$BLAS_VENDOR" ]]; then
    BLAS_CMAKE_ARGS=(-DBLA_VENDOR="$BLAS_VENDOR")
    echo "  BLAS and LAPACK: CMake BLA_VENDOR=$BLAS_VENDOR"
else
    BLAS_CMAKE_ARGS=(-UBLA_VENDOR)
    echo "  BLAS and LAPACK: CMake's own search"
fi

for module in common geometry grid istl; do
    "$CURRENT_DIRECTORY/dune-common/bin/dunecontrol" --only=dune-$module cmake "${BLAS_CMAKE_ARGS[@]}"
    "$CURRENT_DIRECTORY/dune-common/bin/dunecontrol" --only=dune-$module make -j"$NJOBS"
done

# ── 3. Build OPM stack ────────────────────────────────────────────────────────

echo ""
echo "========================================"
echo "  Step 3 — build OPM stack"
echo "========================================"

if [[ "$CLEAN_BUILD" == 1 ]]; then
    echo "  CLEAN_BUILD=1: removing build/"
    rm -rf build
fi

mkdir -p build/opm-common
cd "$CURRENT_DIRECTORY/build/opm-common"
cmake -DUSE_MPI=1 \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_PREFIX_PATH="$OPM_PREFIX_PATH" \
      "${BLAS_CMAKE_ARGS[@]}" \
      "$CURRENT_DIRECTORY/opm-common"
make -j"$NJOBS"
cd "$CURRENT_DIRECTORY"

mkdir -p build/opm-grid
cd "$CURRENT_DIRECTORY/build/opm-grid"
cmake -DUSE_MPI=1 \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_PREFIX_PATH="$OPM_PREFIX_PATH" \
      "${BLAS_CMAKE_ARGS[@]}" \
      -DZOLTAN_INCLUDE_DIR="$ZOLTAN_INCLUDE_DIR" \
      -DZOLTAN_LIBRARY="$ZOLTAN_LIBRARY" \
      "$CURRENT_DIRECTORY/opm-grid"
make -j"$NJOBS"
cd "$CURRENT_DIRECTORY"

mkdir -p build/opm-simulators
cd "$CURRENT_DIRECTORY/build/opm-simulators"
cmake -DUSE_MPI=1 \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_PREFIX_PATH="$OPM_PREFIX_PATH" \
      "${BLAS_CMAKE_ARGS[@]}" \
      -DZOLTAN_INCLUDE_DIR="$ZOLTAN_INCLUDE_DIR" \
      -DZOLTAN_LIBRARY="$ZOLTAN_LIBRARY" \
      -DUSE_OPENCL=OFF \
      "$CURRENT_DIRECTORY/opm-simulators"
make -j"$NJOBS" flow
cd "$CURRENT_DIRECTORY"

# ── 4. Build record ───────────────────────────────────────────────────────────
#
#   build/BUILD_COMMITS.txt: the commit and state of every module and of the decks,
#   the compiler, the MPI and the BLAS, and the checksum of the flow binary.

record_module() {   # record_module NAME DIR
    local name=$1 dir=$2 commit ref state=clean
    if ! commit=$(git -C "$dir" rev-parse HEAD 2>/dev/null); then
        printf "%-16s %-42s %-26s %s\n" "$name" "-" "-" "-"     # not a git checkout
        return 0
    fi
    ref=$(git -C "$dir" branch --show-current)
    if [[ -z "$ref" ]]; then
        ref=$(git -C "$dir" describe --tags --exact-match 2>/dev/null || echo "detached")
    fi
    if [[ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]]; then state=modified; fi
    printf "%-16s %-42s %-26s %s\n" "$name" "$commit" "$ref" "$state"
}
file_md5() { { md5sum "$1" 2>/dev/null || md5 -q "$1" 2>/dev/null; } | cut -d' ' -f1; }
first_line() { sed -n '/./{p;q;}'; }
blas=$(loaded_blas build/opm-simulators/bin/flow || true)
{
    cache=build/opm-simulators/CMakeCache.txt
    cxx=$(sed -n 's/^CMAKE_CXX_COMPILER:[A-Z]*=//p' "$cache")
    mpi=$(sed -n 's/^MPIEXEC_EXECUTABLE:[A-Z]*=//p' "$cache")
    cpu=$(sed -n 's/^model name[^:]*: *//p' /proc/cpuinfo 2>/dev/null | first_line || true)
    if [[ -z "$cpu" ]]; then cpu=$(sysctl -n machdep.cpu.brand_string 2>/dev/null || uname -m); fi
    echo "# Written by setup_bench_env.sh on $(date '+%F %T') after building flow."
    echo "# compiler: $("$cxx" --version 2>/dev/null | first_line || true)"
    echo "# MPI:      $("${mpi:-mpirun}" --version 2>/dev/null | first_line || true)"
    echo "# CPU:      $cpu"
    echo "# BLAS:     ${blas:-unknown}"
    echo "# module          commit                                     ref                        state"
    record_module cprepo "$CURRENT_DIRECTORY"
    for module in dune-common dune-geometry dune-grid dune-istl opm-common opm-grid opm-simulators decks; do
        record_module "$module" "$CURRENT_DIRECTORY/$module"
    done
    printf "%-16s %-42s %s\n" "flow" "$(file_md5 build/opm-simulators/bin/flow)" "build/opm-simulators/bin/flow (md5)"
} > build/BUILD_COMMITS.txt
case "${blas%%,*}" in
    ""|*openblas*) ;;
    *) echo ""
       echo "  NOTE: flow takes its BLAS from ${blas%%,*}."
       echo "        The published results were computed with OpenBLAS; with another BLAS"
       echo "        the iteration counts of some decks differ slightly." ;;
esac

# ── Done ──────────────────────────────────────────────────────────────────────

echo ""
echo "========================================"
echo "  Setup complete"
echo "  flow binary : $CURRENT_DIRECTORY/build/opm-simulators/bin/flow"
echo "  build record: $CURRENT_DIRECTORY/build/BUILD_COMMITS.txt"
echo "  decks       : $CURRENT_DIRECTORY/decks/"
echo ""
echo "  The table, quick (73 runs, about 2 1/2 h at 32 ranks x 2 threads; DRY_RUN=1 prints the plan):"
echo "    DEFAULT_RUNS=1 SEEDS=0 ./bench_neural_cpr_table.sh"
echo "  The full table of the paper (141 runs, about 5 h):"
echo "    ./bench_neural_cpr_table.sh"
echo "  The SPE11A and SPE11B tables (98 runs, about 4 1/2 h):"
echo "    ./bench_spe11_tables.sh"
echo ""
echo "  Flow's default against the neural models on a deck of your own:"
echo "    ./tools/compare_neural_cpr.sh --deck /path/to/CASE.DATA"
echo "========================================"
