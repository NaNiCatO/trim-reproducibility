#!/usr/bin/env bash
# Exp 4 follow-up: does a larger ef recover the recall lost at high gamma?
# (Paper Fig 16 reports NYTimes gamma=0.85 -> recall 0.977, GloVe gamma=0.8 -> 0.97;
#  at ef=160 we see 0.899 / 0.815.) Output -> results/exp4/<ds>_tHNSW_gamma_ef.csv
set -euo pipefail
TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IDX="$TRIM_WORK/index"; D="$TRIM_WORK/data"
export OMP_NUM_THREADS=1 TRIM_FREE_BASE=1
# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
cd "$TRIM_WORK/TRIM/bench"
for spec in "nytimes nytimes-256.hdf5 64" "glove glove-100.hdf5 25"; do
  set -- $spec; ds=$1; f=$2; m=$3
  out="$REPO_DIR/results/exp4/${ds}_tHNSW_gamma_ef.csv"; rm -f "$out"
  python bench.py -qt ann -k 10 -nq 1000 -d "$D/$f" -m trim \
    -b "hnswlib_index_path:\"$IDX/${ds}_hnsw16x500.bin\";M:16;efConstruction:500;pq_index_path:\"$IDX/${ds}_pq${m}x8.bin\";pq_m:$m;pq_nbits:8;dco:\"trim\"" \
    -s "enable_batch_dco:[true];gamma:[0.6,0.7,0.75,0.8,0.85];ef:[160,640,2560]" \
    -si "$IDX/${ds}_thnsw.empty" -sr "$out" 2>&1 | grep -E "Error|error|Killed" || true
  column -s, -t < "$out" | cut -c1-80
done
