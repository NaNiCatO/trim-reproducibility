#!/usr/bin/env bash
# Set up the TRIM reproduction environment on Linux / WSL2 (Ubuntu 22.04 tested).
# No sudo needed if build-essential, git, python3-venv and python3-dev are present.
#
# Usage:  bash env/setup.sh
# Env vars:
#   TRIM_WORK   working dir for venv, TRIM source, data, indexes (default: ~/trim-work)
#   TRIM_COMMIT TRIM commit to pin (default below)
set -euo pipefail

TRIM_WORK="${TRIM_WORK:-$HOME/trim-work}"
TRIM_REPO="https://github.com/petrizhang/TRIM.git"
TRIM_COMMIT="${TRIM_COMMIT:-481811b7d0315b45d24fcfdeb05543f454f3b6da}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "==> Work dir: $TRIM_WORK"
mkdir -p "$TRIM_WORK"

# 1. Check system prerequisites (install with sudo apt if missing)
missing=()
for cmd in g++ git python3; do command -v "$cmd" >/dev/null || missing+=("$cmd"); done
python3 -c "import venv, ensurepip" 2>/dev/null || missing+=("python3-venv")
python3 -c "import sysconfig,os,sys; sys.exit(0 if os.path.exists(os.path.join(sysconfig.get_paths()['include'],'Python.h')) else 1)" || missing+=("python3-dev")
if ((${#missing[@]})); then
  echo "Missing prerequisites: ${missing[*]}"
  echo "Run: sudo apt update && sudo apt install -y build-essential git python3-venv python3-dev"
  exit 1
fi

# 2. Python venv + pinned dependencies
if [[ ! -d "$TRIM_WORK/venv" ]]; then
  python3 -m venv "$TRIM_WORK/venv"
fi
# shellcheck disable=SC1091
source "$TRIM_WORK/venv/bin/activate"
python -m pip install --upgrade pip wheel setuptools >/dev/null
python -m pip install -r "$REPO_DIR/env/requirements.txt"

# 3. Clone TRIM at the pinned commit
if [[ ! -d "$TRIM_WORK/TRIM/.git" ]]; then
  git clone "$TRIM_REPO" "$TRIM_WORK/TRIM"
fi
git -C "$TRIM_WORK/TRIM" fetch --quiet origin
git -C "$TRIM_WORK/TRIM" checkout --quiet "$TRIM_COMMIT"
echo "==> TRIM at $(git -C "$TRIM_WORK/TRIM" rev-parse HEAD)"

# 3b. Guard the AVX-512-only FastScan code so the bindings build on AVX2 CPUs.
python "$REPO_DIR/env/patches/apply_patches.py" "$TRIM_WORK/TRIM"
# 3c. Replace the broken upstream hnswlib baseline wrapper (see the file's docstring).
cp "$REPO_DIR/env/patches/hnsw.py" "$TRIM_WORK/TRIM/bench/hnsw.py"

# 4. Build the Python bindings (trimlib). These compile with -march=native.
#    The upstream CMake build (C++ examples only) hardcodes AVX-512 flags and is
#    not needed for the Python benchmarks, so it is skipped. See docs/modifications.md.
#    Clean first: setuptools does not track header changes, so patched headers
#    would otherwise not be recompiled.
( cd "$TRIM_WORK/TRIM/python" && rm -rf build ./*.so && python setup.py build_ext --inplace && python -m pip install --no-build-isolation . )

# 5. Smoke import
python - <<'EOF'
import trimlib, faiss, hnswlib, numpy, h5py
print("trimlib OK:", trimlib.__file__)
print("faiss", faiss.__version__, "| numpy", numpy.__version__, "| h5py", h5py.__version__)
EOF

echo "==> Done. Activate with: source $TRIM_WORK/venv/bin/activate"
