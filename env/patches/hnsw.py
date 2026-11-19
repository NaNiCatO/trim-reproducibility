"""Plain hnswlib baseline, made compatible with TRIM's bench.py.

Replaces upstream bench/hnsw.py, which lacks the interface bench.py calls
(ann_query, set_data, pruning/distance counters, gamma column).

Why not use `-m trim` with dco "exact" as the baseline: TRIM's HNSW searcher
then uses ExactDCO, whose relaxed_lowerbound() is the exact distance, so most
candidates get their distance computed twice and the pruning counters are not
meaningful. The paper's graph baseline is HNSWLIB, so we call hnswlib directly
on the *same* saved graph that tHNSW uses.

Build args: hnswlib_index_path, M, efConstruction (same as `-m trim`).
Search args: ef (gamma / enable_batch_dco accepted and ignored).
"""
import os

import hnswlib
import numpy as np
from alg import BaseANN


class Algorithm(BaseANN):
    def __init__(self, dim, method_param):
        self.metric = "l2"
        self.method_param = method_param
        self.name = f"hnswlib ({method_param})"
        self.dim = dim
        self.index_path = method_param["hnswlib_index_path"]
        self.p = None
        self._n_queries = 0

    def fit(self, X):
        assert len(X[0]) == self.dim
        if os.path.exists(self.index_path):
            return  # reuse the graph built for tHNSW
        self.p = hnswlib.Index(space=self.metric, dim=self.dim)
        self.p.init_index(max_elements=len(X), ef_construction=self.method_param["efConstruction"],
                          M=self.method_param["M"])
        self.p.add_items(np.asarray(X), np.arange(len(X)))

    def save_index(self, index_path: str) -> None:
        open(index_path, "w").close()  # marker file, like trim.py
        if self.p is not None and not os.path.exists(self.index_path):
            self.p.save_index(self.index_path)

    def load_index(self, index_path: str) -> None:
        self.p = hnswlib.Index(space=self.metric, dim=self.dim)
        self.p.load_index(self.index_path)
        self.p.set_num_threads(1)

    def set_data(self, base_data):
        pass

    def set_query_arguments(self, ef, gamma=0.0, enable_batch_dco=False):
        self.p.set_ef(ef)

    def ann_query(self, v, n):
        return self.p.knn_query(np.expand_dims(v, axis=0), k=n)[0][0]

    # hnswlib computes every visited candidate's distance; it has no pruning counters.
    def get_pruning_ratio(self):
        return 0.0

    def get_actual_distance_computation(self):
        return float("nan")

    def get_total_distance_computation(self):
        return float("nan")

    def freeIndex(self):
        del self.p
