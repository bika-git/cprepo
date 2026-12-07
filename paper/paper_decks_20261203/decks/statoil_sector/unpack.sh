#!/usr/bin/env bash
# The Statoil sector deck of the paper campaign is the gzipped deck of the decks repository
# (SOURCE.txt), unpacked once into this folder (not kept in git: 235 MB).
#   unpack.sh <decks folder>
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
name=Statoil_Feasibility_sim_model_with_depletion_KROSS_INJ_SECTOR_20.DATA
[[ -s "$here/$name" ]] && exit 0
gzip -dc "$1/simulation_models_SMEAHEIA/Simulation_Models_SMEAHEIA/data/$name.gz" > "$here/$name.part"
mv "$here/$name.part" "$here/$name"
