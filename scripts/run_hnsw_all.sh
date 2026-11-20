#!/usr/bin/env bash
# Exp 1 (CMKL-82): tHNSW vs plain hnswlib, QPS vs recall@10 and @100 (paper Fig 8).
# Per dataset: build graph + PQ landmarks (if missing) -> derive gamma at p=1
# (paper default) -> sweep ef for both methods on the same graph.
# HNSW: M=16, efC=500. Landmark PQ m = d/4 (d/8 for GIST), 8 bits (paper Sec 6.1).
#
# Usage: bash scripts/run_hnsw_all.sh [dataset ...]   (default: nytimes glove gist)
# Output -> results/hnsw/. Keep the machine idle while it runs.
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IDX="$TRIM_WORK/index"
OUT="${OUT:-$REPO_DIR/results/hnsw}"
mkdir -p "$OUT" "$IDX"

declare -A FILE=([nytimes]=nytimes-256.hdf5 [glove]=glove-100.hdf5 [gist]=gist-960.hdf5)
declare -A PQM=([nytimes]=64 [glove]=25 [gist]=120)
declare -A NQ=([nytimes]=1000 [glove]=1000 [gist]=1000)
# ef grids: dense enough to interpolate; ef >= k (both libraries use max(ef, k));
# hnswlib needs far larger ef than tHNSW to reach high recall.
declare -A EF_BASE=(
  [10]="[10,20,40,80,160,240,320,480,640,960,1280,1920,2560,3840,5120,7680,10240]"
  [100]="[100,160,240,320,480,640,960,1280,1920,2560,3840,5120,7680,10240]")
declare -A EF_TRIM=(
  [10]="[10,20,40,80,120,160,240,320,480,640,960,1280,1920,2560,3840]"
  [100]="[100,160,240,320,480,640,960,1280]")

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
export TRIM_FREE_BASE=1      # HNSW methods don't need bench.py's Python copy of the base

datasets=("$@"); ((${#datasets[@]})) || datasets=(nytimes glove gist)
for ds in "${datasets[@]}"; do
  data="$TRIM_WORK/data/${FILE[$ds]}"; m=${PQM[$ds]}
  hnsw="$IDX/${ds}_hnsw16x500.bin"; pq="$IDX/${ds}_pq${m}x8.bin"

  echo "######## $ds build   $(date +%T)"
  unset OMP_NUM_THREADS     # build with all cores (not timed)
  python "$REPO_DIR/scripts/build_hnsw.py" "$data" "$hnsw" "$pq" --pq-m "$m" | grep -E "built|exists"

  G=$(python "$REPO_DIR/scripts/derive_gamma.py" --data "$data" --index "$pq" --samples 1000 --queries 200 \
      | tee "$OUT/${ds}_gamma.txt" | awk '$1=="p=1.0"{split($2,a,"="); print a[2]}')
  echo "$ds gamma(p=1)=$G"

  export OMP_NUM_THREADS=1  # single-threaded queries
  B_BASE="hnswlib_index_path:\"$hnsw\";M:16;efConstruction:500"
  B_TRIM="$B_BASE;pq_index_path:\"$pq\";pq_m:$m;pq_nbits:8;dco:\"trim\""
  for k in 10 100; do
    rm -f "$OUT/${ds}_k${k}_HNSW.csv" "$OUT/${ds}_k${k}_tHNSW.csv"
    ( cd "$TRIM_WORK/TRIM/bench"
      echo "######## $ds k=$k HNSW   $(date +%T)"
      /usr/bin/time -v python bench.py -qt ann -k "$k" -nq "${NQ[$ds]}" -d "$data" -m hnsw -b "$B_BASE" \
        -s "gamma:[0.0];ef:${EF_BASE[$k]}" -si "$IDX/${ds}_hnswlib.empty" -sr "$OUT/${ds}_k${k}_HNSW.csv" 2>&1 \
        | grep -E "Maximum resident|Error|error|Killed" || true
      echo "######## $ds k=$k tHNSW  $(date +%T)"
      /usr/bin/time -v python bench.py -qt ann -k "$k" -nq "${NQ[$ds]}" -d "$data" -m trim -b "$B_TRIM" \
        -s "enable_batch_dco:[true];gamma:[$G];ef:${EF_TRIM[$k]}" -si "$IDX/${ds}_thnsw.empty" -sr "$OUT/${ds}_k${k}_tHNSW.csv" 2>&1 \
        | grep -E "Maximum resident|Error|error|Killed" || true )
  done
done
echo "==> done $(date +%T): $OUT"
