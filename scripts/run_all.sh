#!/usr/bin/env bash
# One-command reproduction of every result and figure in report/report.pdf.
#
#   bash env/setup.sh              # once: venv, pinned deps, patched TRIM build
#   bash scripts/run_all.sh        # everything below (~5 h on our laptop, sum of measured stages)
#   bash scripts/run_all.sh quick  # NYTimes Exp 1 only, no repeats (~15 min)
#
# Builds run multi-threaded; all timed queries are single-threaded. Keep the
# machine idle while it runs: QPS is sensitive to background load.
# Any failed benchmark run stops the pipeline (see bench_run in common.sh).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
MODE="${1:-full}"
activate_venv
cd "$REPO_DIR"

if [[ "$MODE" == quick ]]; then
  bash "$SCRIPTS_DIR/download_data.sh" nytimes
  bash "$SCRIPTS_DIR/run_hnsw_all.sh" nytimes                         # Exp 1
  python "$SCRIPTS_DIR/pareto.py" results/hnsw/nytimes_*.csv --targets 0.95 0.98
  echo "quick mode done (NYTimes Exp 1)"; exit 0
fi

bash "$SCRIPTS_DIR/download_data.sh"            # 0. data
bash "$SCRIPTS_DIR/run_hnsw_all.sh"             # 1. Exp 1 -> results/hnsw (builds graphs, derives gamma)
bash "$SCRIPTS_DIR/run_ivf_all.sh"              # 2. Exp 2 -> results/ivf  (builds IVFPQ, derives gamma)
bash "$SCRIPTS_DIR/run_exp34.sh"                # 3. Exp 3 + 4 -> results/exp3, results/exp4
bash "$SCRIPTS_DIR/run_repeats.sh" 3            # 4. 3 trials of Exp 1 + 2 -> results/repeats
python "$SCRIPTS_DIR/aggregate_repeats.py"
python plots/make_plots.py                      # 5. figures + table (Exp 5 sim included)
echo "==> all done: see results/comparison_table.md and plots/"
