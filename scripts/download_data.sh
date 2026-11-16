#!/usr/bin/env bash
# Download and verify the TRIM benchmark datasets from Hugging Face.
#
# Usage:  bash scripts/download_data.sh [dataset ...]
#         datasets: nytimes glove gist   (default: all three)
# Env vars:
#   TRIM_WORK  working dir (default: ~/trim-work); files go to $TRIM_WORK/data
#
# Idempotent: files whose SHA-256 already matches are skipped.
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
DATA_DIR="$TRIM_WORK/data"
HF_REPO="songyitong/TRIM_Datasets"
HF_REVISION="e7dc2bd9c99e1ef8c7a4ce46102c0bc06923e3f8"   # pinned dataset commit

declare -A FILE=(
  [nytimes]="nytimes-256.hdf5"
  [glove]="glove-100.hdf5"
  [gist]="gist-960.hdf5"
)
declare -A SHA256=(
  [nytimes]="a297f02a033201793b7ea2c280d8c9b25cdf9a64d2bcbd6ae3d5440a1dd339e8"
  [glove]="4706527f1640668aaa2c8dfa4a55738967c9616394e00dd00f3dee719bb494ee"
  [gist]="46dbe4dbdc2370e735320cf49e5cdc244731f5afe35aaab00490ee02a3d70b19"
)

datasets=("$@")
((${#datasets[@]})) || datasets=(nytimes glove gist)

# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
mkdir -p "$DATA_DIR"

for ds in "${datasets[@]}"; do
  f="${FILE[$ds]:?unknown dataset: $ds (choose: ${!FILE[*]})}"
  path="$DATA_DIR/$f"

  if [[ -f "$path" ]] && echo "${SHA256[$ds]}  $path" | sha256sum --check --status; then
    echo "==> $f already present and verified"
  else
    echo "==> Downloading $f"
    python - "$HF_REPO" "$HF_REVISION" "$f" "$DATA_DIR" <<'EOF'
import sys
from huggingface_hub import hf_hub_download
repo, rev, fname, out = sys.argv[1:]
hf_hub_download(repo_id=repo, repo_type="dataset", revision=rev, filename=fname, local_dir=out)
EOF
    echo "${SHA256[$ds]}  $path" | sha256sum --check
  fi

  # Shape check: train/test/neighbors present and consistent
  python - "$path" <<'EOF'
import sys, h5py
with h5py.File(sys.argv[1], "r") as f:
    tr, te, nb = f["train"], f["test"], f["neighbors"]
    assert tr.ndim == 2 and te.ndim == 2 and tr.shape[1] == te.shape[1], "dim mismatch"
    assert nb.shape[0] == te.shape[0], "neighbors/test count mismatch"
    keys = sorted(f.keys())
    print(f"    train={tr.shape} test={te.shape} neighbors={nb.shape} dtype={tr.dtype} keys={keys}")
EOF
done
echo "==> Data ready in $DATA_DIR"
