#!/usr/bin/env bash
# Exp 3 (CMKL-84, paper Fig 9-10) and Exp 4 (CMKL-85, paper Fig 16).
#
# Exp 3 needs a distance-computation count for plain HNSW, which hnswlib's Python
# API does not expose. TRIM's HNSW searcher with dco "exact" runs the same
# best-first search (its recall matches hnswlib at every ef, see results/smoke)
# and counts every newly visited neighbour, i.e. the exact distances plain HNSW
# computes. Its QPS is NOT used (it computes some distances twice).
# tHNSW / tIVFPQ / IVFPQ counts come from the Exp 1 / IVF CSVs.
#
# Exp 4 sweeps gamma at a fixed ef / nprobe on NYTimes and GloVe (the paper's
# Fig 16 datasets): recall, QPS, pruning ratio. gamma=0 is the classic
# (unrelaxed) triangle-inequality bound.
#
# Output -> results/exp3/, results/exp4/. Keep the machine idle.
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IDX="$TRIM_WORK/index"; D="$TRIM_WORK/data"
mkdir -p "$REPO_DIR/results/exp3" "$REPO_DIR/results/exp4"
export OMP_NUM_THREADS=1 TRIM_FREE_BASE=1

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
cd "$TRIM_WORK/TRIM/bench"

declare -A FILE=([nytimes]=nytimes-256.hdf5 [glove]=glove-100.hdf5 [gist]=gist-960.hdf5)
declare -A PQM=([nytimes]=64 [glove]=25 [gist]=120)

# ---- Exp 3: plain-HNSW distance counts (k=10, same ef grid as Exp 1) ----
for ds in nytimes glove gist; do
  out="$REPO_DIR/results/exp3/${ds}_k10_HNSWcount.csv"; rm -f "$out"
  echo "######## exp3 $ds exact-count  $(date +%T)"
  python bench.py -qt ann -k 10 -nq 1000 -d "$D/${FILE[$ds]}" -m trim \
    -b "hnswlib_index_path:\"$IDX/${ds}_hnsw16x500.bin\";M:16;efConstruction:500;dco:\"exact\"" \
    -s "enable_batch_dco:[false];gamma:[0.0];ef:[10,20,40,80,160,240,320,480,640,960,1280,1920,2560,3840,5120]" \
    -si "$IDX/${ds}_hnsw_exact.empty" -sr "$out" 2>&1 | grep -E "Error|error|Killed" || true
done

# ---- Exp 4: gamma sweep ----
GAMMAS="[0.0,0.2,0.4,0.5,0.6,0.65,0.7,0.75,0.8,0.85,0.9,0.95,1.0]"
for ds in nytimes glove; do
  m=${PQM[$ds]}; hnsw="$IDX/${ds}_hnsw16x500.bin"
  out="$REPO_DIR/results/exp4/${ds}_tHNSW_gamma.csv"; rm -f "$out"
  echo "######## exp4 $ds tHNSW  $(date +%T)"
  python bench.py -qt ann -k 10 -nq 1000 -d "$D/${FILE[$ds]}" -m trim \
    -b "hnswlib_index_path:\"$hnsw\";M:16;efConstruction:500;pq_index_path:\"$IDX/${ds}_pq${m}x8.bin\";pq_m:$m;pq_nbits:8;dco:\"trim\"" \
    -s "enable_batch_dco:[true];gamma:$GAMMAS;ef:[160]" \
    -si "$IDX/${ds}_thnsw.empty" -sr "$out" 2>&1 | grep -E "Error|error|Killed" || true
done

# tIVFPQ needs the Python base array (keeps a pointer): no TRIM_FREE_BASE
unset TRIM_FREE_BASE
for spec in "nytimes 16" "glove 10"; do
  set -- $spec; ds=$1; m=$2; bin="$IDX/${ds}_ivfpq4096x${m}.bin"
  out="$REPO_DIR/results/exp4/${ds}_tIVFPQ_gamma.csv"; rm -f "$out"
  echo "######## exp4 $ds tIVFPQ  $(date +%T)"
  python bench.py -qt ann -k 10 -nq 1000 -d "$D/${FILE[$ds]}" -m tIVFPQ \
    -b "ivfpq_index_path:\"$bin\";C:4096;m:$m;nbits:8" \
    -s "trim_opened:[true];gamma:$GAMMAS;k_factor:[0.0];nprobe:[320]" \
    -si "$bin" -sr "$out" 2>&1 | grep -E "Error|error|Killed" || true
done
echo "==> done $(date +%T)"
