# IVF: tIVFPQ vs IVFPQ at matched recall (corrected, CMKL-83)

`scripts/run_ivf_all.sh` → CSVs here; `scripts/pareto.py` → tables below (log-QPS interpolated along each method's Pareto frontier). Run 2026-11-19 in one batch with the machine idle, after the tIVFPQ memory-leak fix (docs/modifications.md #13). This **supersedes** `results/diag_ivfpq/` and the QPS tables in `results/ivf_checks/`.

**Protocol**
- k=10, single-threaded, 4096 IVF lists, 8-bit PQ, 1,000 queries (500 for NYTimes at nprobe ≥ 1024).
- **IVFPQ:** FAISS IVFPQ search, then exact rerank of the top k·k_factor candidates. k_factor is swept from 1 to 1000; each recall level uses the baseline's best frontier.
- **tIVFPQ:** sweeps nprobe and γ. The γ grid includes the p=1 value from `scripts/derive_gamma.py` (NYTimes 0.749, GloVe 0.511 / 0.537, GIST 0.621 = README's 0.62).
- **PQ m:** the paper's (Fig 17) for NYTimes (d/16 = 16) and GIST (d/32 = 30). The paper doesn't name GloVe's m, so we test m=10 (≈d/16, the nearest divisor of 100) and m=25 (d/4).

## Best QPS at matched recall

| recall ≥ | NYTimes m=16 IVFPQ | NYTimes m=16 tIVFPQ | GloVe m=10 IVFPQ | GloVe m=10 tIVFPQ | GloVe m=25 IVFPQ | GloVe m=25 tIVFPQ | GIST m=30 IVFPQ | GIST m=30 tIVFPQ |
|---|---|---|---|---|---|---|---|---|
| 0.80 | 1,131 | 671 | 2,246 | 1,792 | 4,080 | 3,335 | 783 | 571 |
| 0.90 | 275 | 249 | 697 | 674 | 1,413 | 1,127 | 581 | 402 |
| 0.93 | 150 | 158 | 469 | 450 | 775 | 645 | 502 | 327 |
| **0.95** | — (max 0.948) | **117** | 330 | 332 | **505** | 355 | **451** | 244 |
| 0.97 | — | **71** | **227** | 213 | **401** | 337 | **312** | 177 |
| 0.99 | — | — | — | — | **206** | 177 | **188** | 119 |

NYTimes rows from 0.90 up use the nprobe ≥ 1024 sweep (`nytimes_m16_hi_*`). The NYTimes m sweep (m = 8, 32, 64; `nytimes_m*_*.csv`) agrees: below about 0.85 recall IVFPQ is faster at every m.

## Paper vs ours at 95% recall, k=10

| Dataset | Paper (tIVFPQ vs IVFPQ) | Ours | Verdict |
|---|---|---|---|
| GloVe | **+142%** | m=10: **±0%** (332 vs 330); m=25: **−30%** (355 vs 505) | ❌ Does not hold |
| NYTimes | **+88%** | tIVFPQ reaches 0.95 (117 QPS); IVFPQ cannot (max 0.948 even with 10,000 reranks). At 0.93: **+5%** | ⚠️ Only in reach: tIVFPQ attains a recall the baseline can't |
| GIST | **+9%** | **−46%** (244 vs 451) | ❌ Does not hold |

## Interpretation
- **tIVFPQ never beats a tuned IVFPQ on speed at matched recall** by more than noise (about ±20% between runs here).
- **Its one real advantage is reach.** With coarse PQ (NYTimes m=16) a reranked IVFPQ cannot get above about 0.95 recall even with 10,000 reranks, while tIVFPQ reaches 0.98. That matches the paper's own argument that tIVFPQ eliminates "the need to pre-define k′".
- **At every recall the baseline can reach, a few hundred to a few thousand exact reranks are cheaper** than tIVFPQ's per-candidate lower-bound work plus its exact distances. Its pruning ratio stays below the paper's "up to 99%" at a γ that keeps recall.
- **Likely reasons the paper reports large gains:**
  1. The baseline's k′ is tuned per recall level here; the paper's is unreported ("default settings").
  2. AVX2 here vs AVX-512 on the paper's machine.
  3. Possibly different FAISS versions.
