# Shared settings and helpers for the experiment scripts. Source it:
#   source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# Callers should already have `set -euo pipefail`.

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS_DIR="$REPO_DIR/scripts"
DATA_DIR="$TRIM_WORK/data"
INDEX_DIR="$TRIM_WORK/index"
BENCH_DIR="$TRIM_WORK/TRIM/bench"
LOG_DIR="$TRIM_WORK/logs"
GAMMA_DIR="$REPO_DIR/results/gamma"    # one file per index: derive_gamma.py output
mkdir -p "$INDEX_DIR" "$LOG_DIR" "$GAMMA_DIR"

# ---- datasets and index parameters (paper Sec 6.1) ----
declare -A DATA_FILE=([nytimes]=nytimes-256.hdf5 [glove]=glove-100.hdf5 [gist]=gist-960.hdf5)
declare -A LANDMARK_PQ_M=([nytimes]=64 [glove]=25 [gist]=120)   # tHNSW landmarks: d/4, GIST d/8
# IVFPQ indexes as "dataset m": paper's m (NYTimes d/16, GIST d/32), GloVe m=10/25
# (paper gives none), NYTimes m=8/32/64 for the m-sensitivity diagnostic.
IVF_INDEXES=("nytimes 8" "nytimes 16" "nytimes 32" "nytimes 64" "glove 10" "glove 25" "gist 30")

data_path()      { echo "$DATA_DIR/${DATA_FILE[$1]}"; }
hnsw_index()     { echo "$INDEX_DIR/${1}_hnsw16x500.bin"; }
landmark_index() { echo "$INDEX_DIR/${1}_pq${LANDMARK_PQ_M[$1]}x8.bin"; }
ivf_index()      { echo "$INDEX_DIR/${1}_ivfpq4096x${2}.bin"; }

activate_venv() {
  # shellcheck disable=SC1091
  source "$TRIM_WORK/venv/bin/activate"
}

# bench_run <result.csv> <bench.py args without -sr>
# Runs TRIM's bench.py, logging to $LOG_DIR. Fails (non-zero) if bench.py fails,
# is killed (e.g. OOM), or writes no CSV, and prints the log tail.
bench_run() {
  local csv=$1; shift
  local log="$LOG_DIR/$(basename "${csv%.csv}").log"
  rm -f "$csv"
  if ! (cd "$BENCH_DIR" && /usr/bin/time -v python bench.py "$@" -sr "$csv") >"$log" 2>&1 \
     || [[ ! -s "$csv" ]]; then
    echo "!! bench.py failed for $(basename "$csv") — log: $log" >&2
    tail -n 15 "$log" >&2
    return 1
  fi
  grep -m1 "Maximum resident" "$log" || true
}

# gamma_p1 <data.hdf5> <index.bin>
# Prints the gamma derived at p=1 (paper default) for this index's landmarks.
# Derives with scripts/derive_gamma.py into $GAMMA_DIR/<index>.txt; with
# REUSE_GAMMA=1 an existing file is reused (repeat trials). Fails if no value.
gamma_p1() {
  local data=$1 index=$2
  local file="$GAMMA_DIR/$(basename "${index%.bin}").txt"
  if [[ "${REUSE_GAMMA:-0}" != 1 || ! -s "$file" ]]; then
    python "$SCRIPTS_DIR/derive_gamma.py" --data "$data" --index "$index" \
      --samples 1000 --queries 200 > "$file"
  fi
  local g
  g=$(tr -d '\r' < "$file" | awk '$1=="p=1.0"{split($2,a,"="); print a[2]}')
  if [[ ! "$g" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    echo "!! no gamma at p=1 in $file" >&2
    return 1
  fi
  echo "$g"
}
