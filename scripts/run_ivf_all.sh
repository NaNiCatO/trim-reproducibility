#!/usr/bin/env bash
# Exp 2 (CMKL-83): IVFPQ baseline vs tIVFPQ at matched recall, k=10.
# The baseline sweeps nprobe x rerank factor (k_factor), so it gets its best
# rerank depth at each recall level; tIVFPQ sweeps nprobe x gamma, where the
# gamma grid includes the value derived at p=1 for that index's landmarks.
# Both methods run back to back per index. Indexes are built if missing.
#
# Env: OUT (default results/ivf); IVF_SETS=paper skips the NYTimes m=8/32/64
#      diagnostic sweeps (used for repeats); REUSE_GAMMA=1 reuses results/gamma.
# Keep the machine idle while it runs.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
OUT="${OUT:-$REPO_DIR/results/ivf}"
IVF_SETS="${IVF_SETS:-all}"
mkdir -p "$OUT"
activate_venv

# sweep <name> <dataset> <m> <nq> <nprobe list> <k_factor list> <extra gammas>
sweep() {
  local name=$1 ds=$2 m=$3 nq=$4 nprobes=$5 kfactors=$6 extra_gammas=$7
  local data index gamma build
  data=$(data_path "$ds"); index=$(ivf_index "$ds" "$m")
  (unset OMP_NUM_THREADS; python "$SCRIPTS_DIR/build_ivfpq.py" "$data" "$index" --m "$m")
  gamma=$(gamma_p1 "$data" "$index")
  build="ivfpq_index_path:\"$index\";C:4096;m:$m;nbits:8"
  export OMP_NUM_THREADS=1
  echo "######## $name IVFPQ   $(date +%T)"
  bench_run "$OUT/${name}_IVFPQ.csv" -qt ann -k 10 -nq "$nq" -d "$data" -m tIVFPQ -b "$build" \
    -s "trim_opened:[false];gamma:[0.0];k_factor:$kfactors;nprobe:$nprobes" -si "$index"
  echo "######## $name tIVFPQ  $(date +%T)  (gamma p=1: $gamma)"
  bench_run "$OUT/${name}_tIVFPQ.csv" -qt ann -k 10 -nq "$nq" -d "$data" -m tIVFPQ -b "$build" \
    -s "trim_opened:[true];gamma:[$gamma,$extra_gammas];k_factor:[0.0];nprobe:$nprobes" -si "$index"
}

KF_LOW="[1.0,2.0,5.0,10.0,20.0,50.0,100.0]"
KF_HIGH="[10.0,20.0,50.0,100.0,200.0,500.0,1000.0]"
NP_LOW="[10,20,40,80,160,320,640]"
NP_GLOVE="[10,20,40,80,160,320,640,1280]"

# NYTimes (d=256): m sweep at low/mid nprobe, then the paper's m=16 at high nprobe
nyt_ms="8 16 32 64"; [[ "$IVF_SETS" == paper ]] && nyt_ms="16"
for m in $nyt_ms; do
  sweep "nytimes_m$m" nytimes "$m" 1000 "$NP_LOW" "$KF_LOW" "0.5,0.6,0.7,0.8"
done
sweep nytimes_m16_hi nytimes 16 500 "[1024,2048,4096]" "$KF_HIGH" "0.6,0.7,0.8"

# GloVe (d=100)
sweep glove_m10 glove 10 1000 "$NP_GLOVE" "[1.0,2.0,5.0,10.0,20.0,50.0,100.0,200.0,500.0]" "0.6,0.7,0.8"
sweep glove_m25 glove 25 1000 "$NP_GLOVE" "[1.0,2.0,5.0,10.0,20.0,50.0,100.0,200.0]" "0.6,0.7,0.8"

# GIST (d=960), paper's m = d/32 = 30
sweep gist_m30 gist 30 1000 "[20,40,80,160,320,640,1280]" "[2.0,5.0,10.0,20.0,50.0,100.0,200.0,500.0]" "0.5,0.7,0.8"

echo "==> done $(date +%T): $OUT"
