"""Build the hnswlib graph and the PQ landmark index used by tHNSW, with low peak memory.

Same parameters as TRIM's bench/trim.py (hnswlib L2, M, efConstruction; faiss
IndexPQ(d, m, 8)), but vectors are streamed from HDF5 in chunks so the full
base array and the index never coexist in RAM (needed for GIST in 7.6 GB WSL).
PQ is trained on a random sample (faiss subsamples PQ training to 65,536
points anyway). Skips anything that already exists.

Usage: python scripts/build_hnsw.py DATA.hdf5 HNSW.bin PQ.bin --pq-m 64 [--M 16 --efc 500]
"""
import argparse
import os
import time

import faiss
import h5py
import hnswlib
import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument("data")
ap.add_argument("hnsw_out")
ap.add_argument("pq_out")
ap.add_argument("--pq-m", type=int, required=True)
ap.add_argument("--M", type=int, default=16)
ap.add_argument("--efc", type=int, default=500)
ap.add_argument("--chunk", type=int, default=100_000)
ap.add_argument("--pq-train", type=int, default=200_000)
args = ap.parse_args()
for out in (args.hnsw_out, args.pq_out):
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)

with h5py.File(args.data, "r") as f:
    train = f["train"]
    n, d = train.shape

    if not os.path.exists(args.hnsw_out):
        t = time.time()
        p = hnswlib.Index(space="l2", dim=d)
        p.init_index(max_elements=n, ef_construction=args.efc, M=args.M)
        for s in range(0, n, args.chunk):
            e = min(n, s + args.chunk)
            p.add_items(train[s:e], np.arange(s, e))
            print(f"  hnsw {e}/{n}  {time.time() - t:.0f}s", flush=True)
        p.save_index(args.hnsw_out)
        del p
        print(f"built {args.hnsw_out} in {time.time() - t:.0f}s")
    else:
        print(f"exists: {args.hnsw_out}")

    if not os.path.exists(args.pq_out):
        t = time.time()
        rng = np.random.default_rng(0)
        sample = np.sort(rng.choice(n, size=min(n, args.pq_train), replace=False))
        pq = faiss.IndexPQ(d, args.pq_m, 8)
        pq.train(train[sample])
        for s in range(0, n, args.chunk):
            pq.add(train[s:min(n, s + args.chunk)])
        faiss.write_index(pq, args.pq_out)
        print(f"built {args.pq_out} in {time.time() - t:.0f}s")
    else:
        print(f"exists: {args.pq_out}")
