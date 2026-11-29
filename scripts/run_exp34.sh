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
# (unrelaxed) triangle-inequality bound. A second sweep repeats it at larger ef.
#
# Needs the Exp 1 and Exp 2 indexes. Output -> results/exp3/, results/exp4/.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
EXP3="$REPO_DIR/results/exp3"; EXP4="$REPO_DIR/results/exp4"
mkdir -p "$EXP3" "$EXP4"
export OMP_NUM_THREADS=1 TRIM_FREE_BASE=1
activate_venv

thnsw_build() {  # <dataset>
  local m=${LANDMARK_PQ_M[$1]}
  echo "hnswlib_index_path:\"$(hnsw_index "$1")\";M:16;efConstruction:500;pq_index_path:\"$(landmark_index "$1")\";pq_m:$m;pq_nbits:8;dco:\"trim\""
}

# ---- Exp 3: plain-HNSW distance counts (k=10, same ef grid as Exp 1) ----
for ds in nytimes glove gist; do
  echo "######## exp3 $ds exact-count  $(date +%T)"
  bench_run "$EXP3/${ds}_k10_HNSWcount.csv" -qt ann -k 10 -nq 1000 -d "$(data_path "$ds")" -m trim \
    -b "hnswlib_index_path:\"$(hnsw_index "$ds")\";M:16;efConstruction:500;dco:\"exact\"" \
    -s "enable_batch_dco:[false];gamma:[0.0];ef:[10,20,40,80,160,240,320,480,640,960,1280,1920,2560,3840,5120]" \
    -si "$INDEX_DIR/${ds}_hnsw_exact.empty"
done

# ---- Exp 4: gamma sweeps ----
GAMMAS="[0.0,0.2,0.4,0.5,0.6,0.65,0.7,0.75,0.8,0.85,0.9,0.95,1.0]"
for ds in nytimes glove; do
  echo "######## exp4 $ds tHNSW  $(date +%T)"
  bench_run "$EXP4/${ds}_tHNSW_gamma.csv" -qt ann -k 10 -nq 1000 -d "$(data_path "$ds")" -m trim \
    -b "$(thnsw_build "$ds")" -s "enable_batch_dco:[true];gamma:$GAMMAS;ef:[160]" \
    -si "$INDEX_DIR/${ds}_thnsw.empty"
  # Does a larger ef recover the recall lost at high gamma? (paper Fig 16 values)
  echo "######## exp4 $ds tHNSW larger ef  $(date +%T)"
  bench_run "$EXP4/${ds}_tHNSW_gamma_ef.csv" -qt ann -k 10 -nq 1000 -d "$(data_path "$ds")" -m trim \
    -b "$(thnsw_build "$ds")" -s "enable_batch_dco:[true];gamma:[0.6,0.7,0.75,0.8,0.85];ef:[160,640,2560]" \
    -si "$INDEX_DIR/${ds}_thnsw.empty"
done

# tIVFPQ keeps a pointer to bench.py's Python base array: no TRIM_FREE_BASE
unset TRIM_FREE_BASE
declare -A EXP4_IVF_M=([nytimes]=16 [glove]=10)
for ds in nytimes glove; do
  index=$(ivf_index "$ds" "${EXP4_IVF_M[$ds]}")
  echo "######## exp4 $ds tIVFPQ  $(date +%T)"
  bench_run "$EXP4/${ds}_tIVFPQ_gamma.csv" -qt ann -k 10 -nq 1000 -d "$(data_path "$ds")" -m tIVFPQ \
    -b "ivfpq_index_path:\"$index\";C:4096;m:${EXP4_IVF_M[$ds]};nbits:8" \
    -s "trim_opened:[true];gamma:$GAMMAS;k_factor:[0.0];nprobe:[320]" -si "$index"
done
echo "==> done $(date +%T)"
