#!/usr/bin/env bash
# Re-run every IVF matched-recall sweep (IVFPQ baseline + tIVFPQ) in one batch,
# after the tIVFPQ memory-leak fix (env/patches/apply_patches.py), so both
# methods are measured under the same conditions. Indexes must already exist
# (scripts/diag_ivfpq.sh, scripts/ivf_checks.sh, scripts/ivf_gist.sh build them).
# Gamma values at p=1 come from scripts/derive_gamma.py (results/ivf_checks/gamma.txt).
#
# Output -> results/ivf/<name>_{IVFPQ,tIVFPQ}.csv. Keep the machine idle while it runs.
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IDX="$TRIM_WORK/index"
D="$TRIM_WORK/data"
OUT="${OUT:-$REPO_DIR/results/ivf}"
# IVF_SETS=paper skips the NYTimes m=8/32/64 diagnostic sweeps (used for repeats)
IVF_SETS="${IVF_SETS:-all}"
mkdir -p "$OUT"
export OMP_NUM_THREADS=1

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
cd "$TRIM_WORK/TRIM/bench"

sweep() {  # name data index m nq nprobe kfactors gammas
  local name=$1 data=$2 bin=$3 m=$4 nq=$5 np=$6 kf=$7 gm=$8
  local B="ivfpq_index_path:\"$bin\";C:4096;m:$m;nbits:8"
  rm -f "$OUT/${name}_IVFPQ.csv" "$OUT/${name}_tIVFPQ.csv"
  echo "######## $name IVFPQ   $(date +%T)"
  python bench.py -qt ann -k 10 -nq "$nq" -d "$data" -m tIVFPQ -b "$B" \
    -s "trim_opened:[false];gamma:[0.0];k_factor:$kf;nprobe:$np" \
    -si "$bin" -sr "$OUT/${name}_IVFPQ.csv" 2>&1 | grep -E "Error|error|Killed" || true
  echo "######## $name tIVFPQ  $(date +%T)"
  python bench.py -qt ann -k 10 -nq "$nq" -d "$data" -m tIVFPQ -b "$B" \
    -s "trim_opened:[true];gamma:$gm;k_factor:[0.0];nprobe:$np" \
    -si "$bin" -sr "$OUT/${name}_tIVFPQ.csv" 2>&1 | grep -E "Error|error|Killed" || true
}

KF_LO="[1.0,2.0,5.0,10.0,20.0,50.0,100.0]"
KF_HI="[10.0,20.0,50.0,100.0,200.0,500.0,1000.0]"

# NYTimes (d=256): m sweep at low/mid nprobe, then paper's m=16 at high nprobe
MS="8 16 32 64"; [[ "$IVF_SETS" == paper ]] && MS="16"
for m in $MS; do
  sweep "nytimes_m$m" "$D/nytimes-256.hdf5" "$IDX/nytimes_ivfpq4096x$m.bin" "$m" 1000 \
    "[10,20,40,80,160,320,640]" "$KF_LO" "[0.5,0.6,0.7,0.749,0.8]"
done
sweep nytimes_m16_hi "$D/nytimes-256.hdf5" "$IDX/nytimes_ivfpq4096x16.bin" 16 500 \
  "[1024,2048,4096]" "$KF_HI" "[0.6,0.7,0.749,0.8]"

# GloVe (d=100)
sweep glove_m10 "$D/glove-100.hdf5" "$IDX/glove_ivfpq4096x10.bin" 10 1000 \
  "[10,20,40,80,160,320,640,1280]" "[1.0,2.0,5.0,10.0,20.0,50.0,100.0,200.0,500.0]" "[0.511,0.6,0.7,0.8]"
sweep glove_m25 "$D/glove-100.hdf5" "$IDX/glove_ivfpq4096x25.bin" 25 1000 \
  "[10,20,40,80,160,320,640,1280]" "[1.0,2.0,5.0,10.0,20.0,50.0,100.0,200.0]" "[0.537,0.6,0.7,0.8]"

# GIST (d=960), paper's m=d/32=30; README gamma 0.62, derived 0.621
sweep gist_m30 "$D/gist-960.hdf5" "$IDX/gist_ivfpq4096x30.bin" 30 1000 \
  "[20,40,80,160,320,640,1280]" "[2.0,5.0,10.0,20.0,50.0,100.0,200.0,500.0]" "[0.5,0.621,0.7,0.8]"

echo "==> done $(date +%T): $OUT"
