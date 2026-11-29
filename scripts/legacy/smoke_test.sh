#!/usr/bin/env bash
# End-to-end smoke test on NYTimes (smallest dataset): builds indexes, runs a
# small search sweep for TRIM and its baselines, writes CSVs to results/smoke/.
#
# Usage:  bash scripts/smoke_test.sh
# Env vars: TRIM_WORK (default ~/trim-work), NQ (queries, default 1000)
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
NQ="${NQ:-1000}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DATA="$TRIM_WORK/data/nytimes-256.hdf5"
IDX="$TRIM_WORK/index"
OUT="$REPO_DIR/results/smoke"
mkdir -p "$IDX" "$OUT"
rm -f "$OUT"/*.csv   # bench.py appends, so start clean

# Single-threaded queries (see scripts/diag_ivfpq.sh for why this must be set here).
export OMP_NUM_THREADS=1

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
cd "$TRIM_WORK/TRIM/bench"

# NYTimes: d=256 -> PQ m=d/4=64 (paper default), 8 bits. gamma=0.7 is the paper's
# reported value for NYTimes at p=1 (Fig. 6); per-dataset gamma derivation comes later.
HNSW_BIN="$IDX/nytimes_hnsw16x500.bin"
PQ_BIN="$IDX/nytimes_pq64x8.bin"
IVFPQ_BIN="$IDX/nytimes_ivfpq4096x64.bin"
# gamma is unused by exact search but bench.py's CSV writer requires the column.
EF="[10,20,40,80,160,320,640]"
NPROBE="[5,10,20,40,80]"

run() { echo; echo "######## $1"; shift; /usr/bin/time -v python bench.py "$@" 2>&1 \
        | grep -E "Index built|recall|Maximum resident|Elapsed \(wall|Error|error" ; }

run "HNSW baseline (plain hnswlib, same graph)" \
  -qt ann -k 10 -nq "$NQ" -d "$DATA" -m hnsw \
  -b "hnswlib_index_path:\"$HNSW_BIN\";M:16;efConstruction:500" \
  -s "gamma:[0.0];ef:$EF" \
  -si "$IDX/nytimes_hnswlib.empty" -sr "$OUT/nytimes_HNSW_k10.csv"

run "tHNSW (TRIM)" \
  -qt ann -k 10 -nq "$NQ" -d "$DATA" -m trim \
  -b "hnswlib_index_path:\"$HNSW_BIN\";M:16;efConstruction:500;pq_index_path:\"$PQ_BIN\";pq_m:64;pq_nbits:8;dco:\"trim\"" \
  -s "enable_batch_dco:[true];gamma:[0.7];ef:$EF" \
  -si "$IDX/nytimes_thnsw.empty" -sr "$OUT/nytimes_tHNSW_k10.csv"

run "IVFPQ baseline (TRIM off, rerank k*10 with exact distances)" \
  -qt ann -k 10 -nq "$NQ" -d "$DATA" -m tIVFPQ \
  -b "ivfpq_index_path:\"$IVFPQ_BIN\";C:4096;m:64;nbits:8" \
  -s "trim_opened:[false];gamma:[0.0];k_factor:[10.0];nprobe:$NPROBE" \
  -si "$IVFPQ_BIN" -sr "$OUT/nytimes_IVFPQ_k10.csv"

run "tIVFPQ (TRIM)" \
  -qt ann -k 10 -nq "$NQ" -d "$DATA" -m tIVFPQ \
  -b "ivfpq_index_path:\"$IVFPQ_BIN\";C:4096;m:64;nbits:8" \
  -s "trim_opened:[true];gamma:[0.7];k_factor:[0.0];nprobe:$NPROBE" \
  -si "$IVFPQ_BIN" -sr "$OUT/nytimes_tIVFPQ_k10.csv"

echo; echo "==> CSVs in $OUT"
for f in "$OUT"/*.csv; do echo "--- $(basename "$f")"; column -s, -t < "$f"; done
