#!/usr/bin/env bash
# Diagnostic for the tIVFPQ-vs-IVFPQ gap seen in the smoke test (CMKL-83).
# On NYTimes, for several PQ sizes m, sweep:
#   IVFPQ baseline: nprobe x k_factor (rerank k*k_factor PQ candidates exactly)
#   tIVFPQ:         nprobe x gamma
# Results -> results/diag_ivfpq/. Summarise with scripts/pareto.py.
#
# Usage: bash scripts/diag_ivfpq.sh [m ...]   (default: 8 16 32 64)
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
NQ="${NQ:-1000}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DATA="$TRIM_WORK/data/nytimes-256.hdf5"
IDX="$TRIM_WORK/index"
OUT="$REPO_DIR/results/diag_ivfpq"
mkdir -p "$IDX" "$OUT"

ms=("$@"); ((${#ms[@]})) || ms=(8 16 32 64)
NPROBE="[10,20,40,80,160,320,640]"

# Single-threaded queries, as in the paper. Must be set before Python starts:
# bench.py sets it only after importing faiss, which has no effect, and the
# default ~39 OpenMP threads slow single-query search (tIVFPQ by ~75%).
export OMP_NUM_THREADS=1

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
cd "$TRIM_WORK/TRIM/bench"

for m in "${ms[@]}"; do
  BIN="$IDX/nytimes_ivfpq4096x${m}.bin"
  B="ivfpq_index_path:\"$BIN\";C:4096;m:$m;nbits:8"
  rm -f "$OUT/nytimes_m${m}_IVFPQ.csv" "$OUT/nytimes_m${m}_tIVFPQ.csv"

  echo "######## m=$m IVFPQ baseline"
  python bench.py -qt ann -k 10 -nq "$NQ" -d "$DATA" -m tIVFPQ -b "$B" \
    -s "trim_opened:[false];gamma:[0.0];k_factor:[1.0,2.0,5.0,10.0,20.0,50.0,100.0];nprobe:$NPROBE" \
    -si "$BIN" -sr "$OUT/nytimes_m${m}_IVFPQ.csv" 2>&1 | grep -E "Index built|Error|error" || true

  echo "######## m=$m tIVFPQ"
  python bench.py -qt ann -k 10 -nq "$NQ" -d "$DATA" -m tIVFPQ -b "$B" \
    -s "trim_opened:[true];gamma:[0.5,0.6,0.7,0.8];k_factor:[0.0];nprobe:$NPROBE" \
    -si "$BIN" -sr "$OUT/nytimes_m${m}_tIVFPQ.csv" 2>&1 | grep -E "Index built|Error|error" || true
done
echo "==> done: $OUT"
