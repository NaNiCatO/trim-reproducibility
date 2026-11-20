# Repeated trials: headline numbers (CMKL-87)

`scripts/run_repeats.sh 3` runs Exp 1 (graph, all datasets, k=10/100) and Exp 2 (IVF at the paper's PQ sizes, k=10) three times: `trial{1,2,3}/`. Each trial runs both methods back to back per dataset. `scripts/aggregate_repeats.py` computes QPS at each recall target per trial (log-QPS interpolated along the Pareto frontier) and reports mean ± sample std over the 3 trials. The speedup is the per-trial ratio TRIM / baseline. Data: `summary.csv`.

Run 2026-11-20, 16:40–18:52, with the machine idle. Single-threaded queries, 1,000 queries per configuration.

**Noise:** across trials the median coefficient of variation of QPS is **5.4%** (max 23.7%). Absolute QPS is somewhat lower than in the single runs (`results/hnsw`, `results/ivf`), which were taken at a different time on the same laptop. Speedup ratios are the stable quantity. **These tables are the ones to cite in the report.**

## Graph: tHNSW vs hnswlib (same graph)

| Setting | recall | hnswlib QPS | tHNSW QPS | speedup | Paper (99% recall) |
|---|---|---|---|---|---|
| NYTimes k=10 | 0.95 | 436 ± 103 | 1,709 ± 67 | **4.07× ± 0.94** | |
| NYTimes k=10 | 0.98 | 104 ± 10 | 224 ± 23 | **2.16× ± 0.10** | +16% (0.99 unreachable here) |
| NYTimes k=100 | 0.99 | 58 ± 2 | 150 ± 9 | **2.57× ± 0.06** | — |
| GloVe k=10 | 0.95 | 607 ± 33 | 811 ± 23 | 1.34× ± 0.04 | |
| GloVe k=10 | 0.99 | 157 ± 8 | 297 ± 7 | **1.89× ± 0.08** | +56% |
| GloVe k=100 | 0.95 | 278 ± 11 | 106 ± 6 | **0.38× ± 0.02** | |
| GloVe k=100 | 0.99 | 88 ± 5 | 106 ± 6 | **1.21× ± 0.01** | +97% |
| GIST k=10 | 0.95 | 368 ± 51 | 962 ± 41 | 2.66× ± 0.52 | |
| GIST k=10 | 0.99 | 127 ± 24 | 280 ± 2 | **2.26× ± 0.50** | +91% |
| GIST k=100 | 0.95 | 246 ± 9 | 249 ± 3 | 1.01× ± 0.03 | |
| GIST k=100 | 0.99 | 88 ± 2 | 218 ± 7 | **2.49× ± 0.15** | +88% |

## IVF: tIVFPQ vs IVFPQ (rerank depth tuned per recall level)

| Setting | recall | IVFPQ QPS | tIVFPQ QPS | speedup | Paper (95% recall) |
|---|---|---|---|---|---|
| NYTimes m=16 | 0.80 | 970 ± 16 | 661 ± 15 | 0.68× ± 0.00 | |
| NYTimes m=16 | 0.93 | 131 ± 5 | 135 ± 5 | 1.03× ± 0.07 | |
| NYTimes m=16 | 0.95 | — (unreachable) | 98 ± 11 | tIVFPQ only | +88% |
| GloVe m=10 | 0.95 | 296 ± 18 | 232 ± 7 | **0.79× ± 0.02** | +142% |
| GloVe m=25 | 0.95 | 328 ± 18 | 307 ± 58 | **0.95× ± 0.23** | +142% |
| GIST m=30 | 0.95 | 313 ± 16 | 160 ± 19 | **0.52× ± 0.08** | +9% |
| GIST m=30 | 0.99 | 141 ± 4 | 83 ± 3 | 0.59× ± 0.01 | |

## Verdicts (with noise accounted for)
- **tHNSW vs HNSW: ✅ holds, mostly with larger margins than the paper.**
  - At 99% recall: GloVe +89% (paper +56%), GIST +126% (+91%), GIST k=100 +149% (+88%).
  - On NYTimes, 0.99 recall@10 is out of reach for both methods on this graph; at 0.98 the speedup is +116%.
  - Exception: GloVe k=100 is only +21% (paper +97%).
  - tHNSW is *slower* than HNSW at lower recall with k=100 (GloVe 0.38× at 0.95; GIST about 1.0×). Its search doesn't trade recall for speed below about 0.95.
- **tIVFPQ vs IVFPQ: ❌ does not hold against a tuned baseline.** tIVFPQ is 0.5–0.95× the baseline's QPS at every recall the baseline can reach. Its only win is reach: on NYTimes it gets past 0.95 recall, which the reranked IVFPQ cannot reach.
- The single-run results had the same signs, but a few magnitudes moved:
  - GloVe IVF m=10 at 0.95: the single run showed a tie; with repeats it's 0.79×.
  - GloVe tHNSW k=100: +10% single run, +21% with repeats.
