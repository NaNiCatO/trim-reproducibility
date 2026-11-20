# Exp 3: distance computations and pruning (CMKL-84, paper Fig 9–10)

`scripts/run_exp34.sh` (count runs) + `scripts/exp34_summary.py` (tables, `plots/exp3_distance_computations.png`). k=10, 1,000 queries.

**How plain HNSW is counted.** hnswlib's Python API doesn't expose distance counts. TRIM's HNSW searcher with `dco:"exact"` runs the same best-first search: its recall matches hnswlib at every ef (e.g. 0.6144 vs 0.6144 at ef=10 on NYTimes). It counts every newly visited neighbour, i.e. every exact distance plain HNSW computes. Only its counts are used, not its QPS. tHNSW counts come from the Exp 1 CSVs.

## Graph: per-query counts at matched recall@10 (interpolated along ef)

| Dataset | recall | HNSW exact distances | tHNSW lower-bound evals | tHNSW exact distances | tHNSW pruning ratio | exact distances saved |
|---|---|---|---|---|---|---|
| NYTimes | 0.95 | 12,462 | 5,740 | 446 | 91.6% | **96.4%** |
| NYTimes | 0.98 | 57,042 | 43,012 | 2,393 | 94.3% | **95.8%** |
| GloVe | 0.98 | 26,971 | 18,084 | 1,161 | 93.3% | **95.7%** |
| GloVe | 0.99 | 43,238 | 32,075 | 1,796 | 94.1% | **95.8%** |
| GIST | 0.95 | 5,091 | 6,028 | 383 | 93.4% | **92.5%** |
| GIST | 0.99 | 14,054 | 18,244 | 1,149 | 93.3% | **91.8%** |

(tHNSW never runs below about 0.96 recall on GloVe, so there's no 0.95 row there. Neither method reaches 0.99 on NYTimes.)

## IVF: cheapest Pareto-frontier config reaching the recall

| Index | recall | IVFPQ exact (rerank depth) | tIVFPQ lower-bound evals | tIVFPQ exact | tIVFPQ pruning |
|---|---|---|---|---|---|
| NYTimes m=16 | 0.93 | 10,000 | 95,976 | 21,045 | 78.0% |
| NYTimes m=16 | 0.95 | — (unreachable) | 172,081 | 27,483 | 84.0% |
| GloVe m=10 | 0.95 | 5,000 | 163,655 | 7,370 | 95.3% |
| GloVe m=25 | 0.95 | 100 | 163,655 | 322 | **99.8%** |
| GIST m=30 | 0.95 | 2,000 | 55,977 | 6,525 | 87.1% |
| GIST m=30 | 0.97 | 2,000 | 109,797 | 7,585 | 92.4% |

## Findings
- **Graph: the pruning claim holds.**
  - tHNSW skips 92–94% of the candidates it bounds. The paper says "up to 99.3%".
  - At the same recall it computes **92–96% fewer exact distances** than plain HNSW, which is where the Exp 1 speedup comes from.
  - On GIST, tHNSW evaluates more candidates (bounds) than HNSW computes distances. Those bounds are cheap table lookups, while each exact 960-d distance is costly.
- **IVF: the "up to 99%" pruning ratio holds,** e.g. 99.8% on GloVe m=25. But it doesn't translate into speed against a tuned IVFPQ:
  - tIVFPQ still evaluates a bound for every code in the probed lists, about 56K–172K per query.
  - With coarse PQ (NYTimes, GloVe m=10, GIST) it computes *more* exact distances than the baseline's rerank needs at the same recall. That is consistent with Exp 2.
- **Related to paper Fig 3:** with γ=0, the classic triangle-inequality bound, pruning is only 0.6–3% on these 100–256-d datasets (results/exp4). Without the relaxed bound, triangle-inequality pruning is useless in high dimensions, as the paper argues.
