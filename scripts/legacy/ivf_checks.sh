#!/usr/bin/env bash
# Follow-up IVF checks for CMKL-83 (after scripts/diag_ivfpq.sh):
#   1. NYTimes, paper's m=16: nprobe up to 4096 to reach the 95% recall operating point
#   2. GloVe (paper's largest IVF gain): build IVFPQ m=10, 25; derive gamma at p=1; sweep
# gamma grid includes the value derived with scripts/derive_gamma.py at p=1.
# Results -> results/ivf_checks/. Summarise with scripts/pareto.py.
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IDX="$TRIM_WORK/index"
OUT="$REPO_DIR/results/ivf_checks"
mkdir -p "$OUT"
export OMP_NUM_THREADS=1   # single-threaded queries (see scripts/diag_ivfpq.sh)

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"

sweep() {  # name data bin m nq nprobe kfactors gammas
  local name=$1 data=$2 bin=$3 m=$4 nq=$5 np=$6 kf=$7 gm=$8
  local B="ivfpq_index_path:\"$bin\";C:4096;m:$m;nbits:8"
  rm -f "$OUT/${name}_IVFPQ.csv" "$OUT/${name}_tIVFPQ.csv"
  ( cd "$TRIM_WORK/TRIM/bench"
    echo "######## $name IVFPQ"
    python bench.py -qt ann -k 10 -nq "$nq" -d "$data" -m tIVFPQ -b "$B" \
      -s "trim_opened:[false];gamma:[0.0];k_factor:$kf;nprobe:$np" \
      -si "$bin" -sr "$OUT/${name}_IVFPQ.csv" 2>&1 | grep -E "Error|error" || true
    echo "######## $name tIVFPQ"
    python bench.py -qt ann -k 10 -nq "$nq" -d "$data" -m tIVFPQ -b "$B" \
      -s "trim_opened:[true];gamma:$gm;k_factor:[0.0];nprobe:$np" \
      -si "$bin" -sr "$OUT/${name}_tIVFPQ.csv" 2>&1 | grep -E "Error|error" || true )
}

derive_p1() {  # data bin -> gamma at p=1
  python "$REPO_DIR/scripts/derive_gamma.py" --data "$1" --index "$2" --samples 1000 --queries 200 \
    | tee -a "$OUT/gamma.txt" | awk '$1=="p=1.0"{split($2,a,"="); print a[2]}'
}

: > "$OUT/gamma.txt"

# 1. NYTimes m=16, high nprobe (500 queries: full scans are slow)
NYT="$TRIM_WORK/data/nytimes-256.hdf5"
NYT_BIN="$IDX/nytimes_ivfpq4096x16.bin"
G_NYT=$(derive_p1 "$NYT" "$NYT_BIN")
echo "NYTimes m=16 gamma(p=1)=$G_NYT"
sweep nytimes_m16_hi "$NYT" "$NYT_BIN" 16 500 "[640,1024,2048,4096]" \
  "[10.0,20.0,50.0,100.0,200.0]" "[0.6,0.7,$G_NYT,0.8]"

# 2. GloVe
GLV="$TRIM_WORK/data/glove-100.hdf5"
for m in 10 25; do
  BIN="$IDX/glove_ivfpq4096x${m}.bin"
  python "$REPO_DIR/scripts/build_ivfpq.py" "$GLV" "$BIN" --m "$m"
  G=$(derive_p1 "$GLV" "$BIN")
  echo "GloVe m=$m gamma(p=1)=$G"
  sweep "glove_m${m}" "$GLV" "$BIN" "$m" 1000 "[10,20,40,80,160,320,640,1280]" \
    "[1.0,2.0,5.0,10.0,20.0,50.0,100.0]" "[0.5,0.6,0.7,$G,0.8]"
done
echo "==> done: $OUT"
