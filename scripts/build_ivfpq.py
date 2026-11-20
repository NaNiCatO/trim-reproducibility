"""Build and save a FAISS IVFPQ index exactly as TRIM's bench/tIVFPQ.py does.

Usage: python scripts/build_ivfpq.py DATA.hdf5 OUT.bin --m 10 [--nlist 4096] [--nbits 8]
"""
import argparse
import os
import time

import faiss
import h5py

ap = argparse.ArgumentParser()
ap.add_argument("data")
ap.add_argument("out")
ap.add_argument("--m", type=int, required=True)
ap.add_argument("--nlist", type=int, default=4096)
ap.add_argument("--nbits", type=int, default=8)
args = ap.parse_args()

os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
if os.path.exists(args.out):
    print(f"exists: {args.out}")
    raise SystemExit
with h5py.File(args.data, "r") as f:
    X = f["train"][:]
t = time.time()
index = faiss.IndexIVFPQ(faiss.IndexFlatL2(X.shape[1]), X.shape[1], args.nlist, args.m, args.nbits)
index.train(X)
index.add(X)
faiss.write_index(index, args.out)
print(f"built {args.out} in {time.time() - t:.0f}s")
