# Exp 1: tHNSW vs HNSW (hnswlib), QPS vs recall (CMKL-82, paper Fig 8)

Produced by `scripts/run_hnsw_all.sh`, with an extended NYTimes ef range appended. Summary from `scripts/pareto.py` (log-QPS interpolated along each method's Pareto frontier).

**Setup**
- Same HNSW graph for both methods: M=16, efConstruction=500, built with `scripts/build_hnsw.py`.
- Landmark PQ: m = d/4 (NYTimes 64, GloVe 25) and d/8 for GIST (120), 8 bits, as in the paper.
- tHNSW uses γ derived at p=1, the paper's default: NYTimes 0.751, GloVe 0.550, GIST 0.685 (README uses 0.67). See `*_gamma.txt`.
- Single-threaded queries, verified by sampling threads and CPU use. 1,000 queries; k=10 and k=100.

## Best QPS at matched recall

| recall ≥ | NYTimes k10 HNSW | NYTimes k10 tHNSW | GloVe k10 HNSW | GloVe k10 tHNSW | GIST k10 HNSW | GIST k10 tHNSW |
|---|---|---|---|---|---|---|
| 0.90 | 2,785 | 4,343 | 1,704 | 962 | 846 | 2,075 |
| 0.95 | 610 | 2,460 | 818 | 962 | 473 | 1,248 |
| 0.98 | 115 | 296 | 347 | 717 | 276 | 603 |
| 0.99 | — | — | 212 | 376 | 172 | 373 |

| recall ≥ | NYTimes k100 HNSW | NYTimes k100 tHNSW | GloVe k100 HNSW | GloVe k100 tHNSW | GIST k100 HNSW | GIST k100 tHNSW |
|---|---|---|---|---|---|---|
| 0.95 | 247 | 284 | 344 | 123 | 283 | 366 |
| 0.98 | 129 | 284 | 174 | 123 | 172 | 366 |
| 0.99 | 82 | 224 | 112 | 123 | 114 | 287 |

## Paper vs ours

| Setting | Paper (at 99% recall) | Ours | Verdict |
|---|---|---|---|
| GIST k=10 | +91% | **+117%** at 0.99 | ✅ Holds |
| GloVe k=10 | +56% | **+77%** at 0.99 | ✅ Holds |
| NYTimes k=10 | +16% | **+157%** at 0.98 (neither method reaches 0.99) | ✅ Direction holds, larger margin |
| GIST k=100 | +88% | **+152%** at 0.99 | ✅ Holds |
| GloVe k=100 | +97% | **+10%** at 0.99 | ⚠️ Partially holds |

## Notes
- **tHNSW can't trade recall for speed at the low end.** Its search queue is unbounded and ordered by lower bound (paper Alg. 1), so even the smallest ef gives high recall: GloVe k=100 reaches 0.996 at ef=100. Below about 0.95 recall, plain HNSW can be faster (GloVe k=10 at 0.90; GloVe k=100 below 0.99). The paper reports only the high-recall end.
- **NYTimes recall@10 is capped by the graph.** Both methods level off at about 0.985 even at ef=15,360, so the 99% point can't be reached with this M=16 graph.
- **Why the speedup appears:** at 0.95 recall on NYTimes, tHNSW computes about 480 exact 256-d distances per query, against roughly 6,500 candidates it bounds cheaply with PQ (pruning ratio about 92%).
- **Noise:** repeating one configuration gave about 20% QPS variation between runs (laptop, WSL). These are single runs; repeat runs are CMKL-87.
- **Measurement fixes before this run:**
  - The earlier ef grid was too coarse, and the old step-wise comparison understated hnswlib by about 1.5× here (it showed 5.6× on NYTimes at 0.95; interpolated it is 4.0×).
  - Below k, ef is clamped to max(ef, k), so the k=100 grids now start at ef=100.
