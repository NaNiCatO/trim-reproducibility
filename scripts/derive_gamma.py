"""Derive TRIM's gamma for a target probability p, using the authors' bench/gamma.py.

Upstream gamma.py hardcodes the authors' paths and only reads plain IndexPQ
files (tHNSW landmarks). This wrapper reuses its functions unchanged and also
supports IVFPQ indexes, where a vector's landmark is its reconstruction
(coarse centroid + decoded residual), which is what tIVFPQ uses.

NYTimes (Gaussian-like) uses the paper's analytic method; other datasets use the
empirical method, as in gamma.py.

Usage (from the venv):
  python scripts/derive_gamma.py --data DATA.hdf5 --index INDEX.bin [--samples 3000] [--queries 200]
"""
import argparse
import os
import pathlib
import sys

import faiss
import h5py
import numpy as np

TRIM_BENCH = pathlib.Path(os.environ.get("TRIM_WORK", pathlib.Path.home() / "trim-work")) / "TRIM/bench"


def load_gamma_functions():
    src = (TRIM_BENCH / "gamma.py").read_text()
    defs = src.split("# Load dataset")[0]  # function definitions only; skip the hardcoded script part
    ns = {}
    sys.path.insert(0, str(TRIM_BENCH))
    exec(compile(defs, "gamma.py", "exec"), ns)
    return ns


def landmarks_for(index, ids):
    if isinstance(index, faiss.IndexIVF):
        index.make_direct_map()
    return np.vstack([index.reconstruct(int(i)) for i in ids]).astype(np.float32)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--index", required=True)
    ap.add_argument("--samples", type=int, default=3000)
    ap.add_argument("--queries", type=int, default=200)
    ap.add_argument("--ps", type=float, nargs="+", default=[0.95, 0.97, 0.99, 0.999, 1.0])
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--method", choices=["auto", "gauss", "empirical"], default="auto")
    args = ap.parse_args()

    np.random.seed(args.seed)
    g = load_gamma_functions()
    with h5py.File(args.data, "r") as f:
        data, query = f["train"][:], f["test"][: args.queries]
    index = faiss.read_index(args.index)
    ids = np.random.choice(index.ntotal, size=args.samples, replace=False)
    sampled, lms = data[ids], landmarks_for(index, ids)

    method = args.method
    if method == "auto":
        method = "gauss" if "nytimes" in args.data else "empirical"
    if method == "gauss":
        gammas = g["compute_gamma_for_Gauss"](args.ps, sampled, lms)
    else:
        gammas = g["compute_gamma_for_others"](args.ps, sampled, lms, query)

    print(f"index={pathlib.Path(args.index).name} method={method} samples={args.samples}")
    for p, gm in zip(args.ps, gammas):
        print(f"  p={p:<6} gamma={float(gm):.3f}")


if __name__ == "__main__":
    main()
