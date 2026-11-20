#!/usr/bin/env bash
# One-command reproduction of every result and figure in report/report.pdf.
#
#   bash env/setup.sh              # once: venv, pinned deps, patched TRIM build
#   bash scripts/run_all.sh        # everything below (~6-8 h on a laptop)
#   bash scripts/run_all.sh quick  # NYTimes only, no repeats (~30 min)
#
# Builds run multi-threaded; all timed queries are single-threaded. Keep the
# machine idle while it runs: QPS is sensitive to background load.
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
MODE="${1:-full}"
S="$REPO_DIR/scripts"
# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
cd "$REPO_DIR"

if [[ "$MODE" == quick ]]; then
  bash "$S/download_data.sh" nytimes
  bash "$S/run_hnsw_all.sh" nytimes                                   # Exp 1
  python "$S/build_ivfpq.py" "$TRIM_WORK/data/nytimes-256.hdf5" "$TRIM_WORK/index/nytimes_ivfpq4096x16.bin" --m 16
  python "$S/pareto.py" results/hnsw/nytimes_*.csv --targets 0.95 0.98
  echo "quick mode done (NYTimes Exp 1; build of IVF index)"; exit 0
fi

# 0. data
bash "$S/download_data.sh"

# 1. Exp 1: graph indexes, gamma(p=1), tHNSW vs hnswlib sweeps -> results/hnsw
bash "$S/run_hnsw_all.sh"

# 2. Exp 2: IVFPQ indexes (multi-threaded build), gamma for IVF landmarks,
#    then IVFPQ vs tIVFPQ sweeps -> results/ivf
unset OMP_NUM_THREADS
for m in 8 16 32 64; do python "$S/build_ivfpq.py" "$TRIM_WORK/data/nytimes-256.hdf5" "$TRIM_WORK/index/nytimes_ivfpq4096x$m.bin" --m "$m"; done
for m in 10 25; do python "$S/build_ivfpq.py" "$TRIM_WORK/data/glove-100.hdf5" "$TRIM_WORK/index/glove_ivfpq4096x$m.bin" --m "$m"; done
python "$S/build_ivfpq.py" "$TRIM_WORK/data/gist-960.hdf5" "$TRIM_WORK/index/gist_ivfpq4096x30.bin" --m 30
mkdir -p results/ivf_checks; : > results/ivf_checks/gamma.txt
for spec in "nytimes-256 nytimes_ivfpq4096x16" "glove-100 glove_ivfpq4096x10" "glove-100 glove_ivfpq4096x25" "gist-960 gist_ivfpq4096x30"; do
  set -- $spec
  python "$S/derive_gamma.py" --data "$TRIM_WORK/data/$1.hdf5" --index "$TRIM_WORK/index/$2.bin" \
    --samples 1000 --queries 200 >> results/ivf_checks/gamma.txt
done
bash "$S/run_ivf_all.sh"

# 3. Exp 3 + Exp 4: distance counts, gamma sweeps -> results/exp3, results/exp4
bash "$S/run_exp34.sh"
bash "$S/run_exp4_ef.sh"

# 4. Repeats (3 trials of Exp 1 + Exp 2) -> results/repeats
bash "$S/run_repeats.sh" 3
python "$S/aggregate_repeats.py"

# 5. Figures + comparison table (Exp 5 synthetic sim included)
python plots/make_plots.py
echo "==> all done: see results/comparison_table.md and plots/"
