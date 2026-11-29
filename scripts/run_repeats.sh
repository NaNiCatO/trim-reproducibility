#!/usr/bin/env bash
# CMKL-87: repeat the headline comparisons (Exp 1 graph, Exp 2 IVF at the
# paper's PQ sizes) N times to measure run-to-run QPS noise.
# Each trial runs both methods back to back per dataset, so they share
# machine conditions. Gamma is reused from results/gamma (derived by the main
# runs), so every trial tests the same gamma.
#
# Usage: bash scripts/run_repeats.sh [N=3]
# Output -> results/repeats/trial<i>/{hnsw,ivf}/; aggregate with
#           python scripts/aggregate_repeats.py
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
N="${1:-3}"
export REUSE_GAMMA=1
for i in $(seq 1 "$N"); do
  echo "================ trial $i/$N  $(date +%T)"
  OUT="$REPO_DIR/results/repeats/trial$i/hnsw" bash "$REPO_DIR/scripts/run_hnsw_all.sh"
  OUT="$REPO_DIR/results/repeats/trial$i/ivf" IVF_SETS=paper bash "$REPO_DIR/scripts/run_ivf_all.sh"
done
echo "==> all trials done $(date +%T)"
