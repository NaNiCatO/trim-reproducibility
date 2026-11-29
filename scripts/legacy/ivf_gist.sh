#!/usr/bin/env bash
# IVF matched-recall check on GIST (CMKL-83), same protocol as scripts/ivf_checks.sh.
# Paper/README setting for GIST tIVFPQ: m = d/32 = 30, 4096 lists, README gamma 0.62.
# Results -> results/ivf_checks/gist_m30_*.csv; peak memory logged to gist_memory.txt.
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO_DIR/results/ivf_checks"
DATA="$TRIM_WORK/data/gist-960.hdf5"
BIN="$TRIM_WORK/index/gist_ivfpq4096x30.bin"
B="ivfpq_index_path:\"$BIN\";C:4096;m:30;nbits:8"
NPROBE="[20,40,80,160,320,640,1280]"
mkdir -p "$OUT"

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"

# Build uses all threads (not timed); queries are single-threaded.
/usr/bin/time -v python "$REPO_DIR/scripts/build_ivfpq.py" "$DATA" "$BIN" --m 30 2>&1 \
  | grep -E "built|exists|Maximum resident" | tee "$OUT/gist_memory.txt"
export OMP_NUM_THREADS=1

G=$(python "$REPO_DIR/scripts/derive_gamma.py" --data "$DATA" --index "$BIN" --samples 1000 --queries 200 \
    | tee -a "$OUT/gamma.txt" | awk '$1=="p=1.0"{split($2,a,"="); print a[2]}')
echo "GIST m=30 gamma(p=1)=$G"

cd "$TRIM_WORK/TRIM/bench"
rm -f "$OUT/gist_m30_IVFPQ.csv" "$OUT/gist_m30_tIVFPQ.csv"
echo "######## GIST IVFPQ"
/usr/bin/time -v python bench.py -qt ann -k 10 -nq 1000 -d "$DATA" -m tIVFPQ -b "$B" \
  -s "trim_opened:[false];gamma:[0.0];k_factor:[2.0,5.0,10.0,20.0,50.0,100.0,200.0,500.0];nprobe:$NPROBE" \
  -si "$BIN" -sr "$OUT/gist_m30_IVFPQ.csv" 2>&1 | grep -E "Maximum resident|Error|error" | tee -a "$OUT/gist_memory.txt" || true
echo "######## GIST tIVFPQ"
/usr/bin/time -v python bench.py -qt ann -k 10 -nq 1000 -d "$DATA" -m tIVFPQ -b "$B" \
  -s "trim_opened:[true];gamma:[0.5,0.62,$G,0.7,0.8];k_factor:[0.0];nprobe:$NPROBE" \
  -si "$BIN" -sr "$OUT/gist_m30_tIVFPQ.csv" 2>&1 | grep -E "Maximum resident|Error|error" | tee -a "$OUT/gist_memory.txt" || true
echo "==> done"
