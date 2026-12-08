# Machine and Flow build of the cno-0008 runs (7-8 Dec 2026)

## Machine
host: cno-0008
CPU(s): 144
Model name: Intel(R) Xeon(R) Platinum 8354H CPU @ 3.10GHz
Thread(s) per core: 2
Core(s) per socket: 18
Socket(s): 4
NUMA node(s): 4
NUMA node0 CPU(s): 0-17,72-89
NUMA node1 CPU(s): 18-35,90-107
NUMA node2 CPU(s): 36-53,108-125
NUMA node3 CPU(s): 54-71,126-143
memory: 1510 GB
os: Ubuntu 24.04.5 LTS, kernel 6.8.0-147-generic
compiler: c++ (Ubuntu 14.2.0-4ubuntu2~24.04.1) 14.2.0
mpi: mpirun (Open MPI) 4.1.6
cmake: cmake version 3.28.3
python: Python 3.12.3

## Flow binary used by every run (FLOW=/home/AD.NORCERESEARCH.NO/bika/workstation/5release/cprepo/build/opm-simulators/bin/flow_linabortA_20261207)
md5: 21a89837cde666e47d930929b7b8d060, size 191175112 bytes, built 2026-12-07 14:13:53 by hand in the release tree /home/AD.NORCERESEARCH.NO/bika/workstation/5release/cprepo/build (not by setup_bench_env.sh)
source: opm-simulators dfe494fdd30a06c7d72010a6138bf262dde4d53b (branch neural-cpr-cnv-2026.10, bika-git/opm-simulators); the binary was built from the working tree four minutes before that tree was committed as dfe494fdd, and repeats the commit's check run spe11a_la_s0 exactly (10000 Newton / 55784 linear / 165 solves ended)
dune-common: 16498181dbadc34bdaf2f424458aa5201e6a95ce (v2.11.0), clean
dune-geometry: 7e8ec771779653f7f39962767adf4114e7378d10 (v2.11.0), clean
dune-grid: 360045cbc742b79b29ec4c583dbe5560eb066ac0 (v2.11.0), clean
dune-istl: 2e4db0b47b7adae3b824d36709b947b867e730a6 (v2.11.0), clean
opm-common: f1caa59f177c50edc7ff75421c6e089822ebefa9 (release/2026.10/rc3-2-gf1caa59f1), clean
opm-grid: c948fced251327be37c69a15263cb25ce1efa3b5 (release/2026.10/rc3-2-gc948fced), clean
decks: bika-git/decks 4c41a055554a51e7d9a31b8087334a9bb0ce1eac (newfolder/cprepo/decks, clean)
cmake CMAKE_BUILD_TYPE:STRING=Release
cmake CMAKE_CXX_COMPILER:FILEPATH=/usr/bin/c++
cmake CMAKE_CXX_FLAGS:STRING=
cmake CMAKE_CXX_FLAGS_RELEASE:STRING=-O3 -DNDEBUG
cmake MPI_CXX_COMPILER:FILEPATH=/usr/bin/mpicxx
cmake USE_OPENMP:BOOL=ON
BLAS loaded by flow:
  libblas.so.3 -> /lib/x86_64-linux-gnu/libblas.so.3
  liblapack.so.3 -> /lib/x86_64-linux-gnu/liblapack.so.3
  libopenblas.so.0 -> /lib/x86_64-linux-gnu/libopenblas.so.0
  libblas.so.3 resolves to /usr/lib/x86_64-linux-gnu/openblas-pthread/libblas.so.3
  liblapack.so.3 resolves to /usr/lib/x86_64-linux-gnu/openblas-pthread/liblapack.so.3
