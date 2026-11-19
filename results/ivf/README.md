# IVF: tIVFPQ vs IVFPQ at matched recall (corrected, CMKL-83)

`scripts/run_ivf_all.sh` → CSVs here; `scripts/pareto.py` → tables below. Run 2026-11-19 in one batch with the machine idle, after the tIVFPQ memory-leak fix (docs/modifications.md #13). This **supersedes** `results/diag_ivfpq/` and the QPS tables in `results/ivf_checks/`.

**Protocol**
- k=10, single-threaded, 4096 IVF lists, 8-bit PQ, 1,000 queries (500 for NYTimes at nprobe ≥ 1024).
- **IVFPQ:** FAISS IVFPQ search, then exact rerank of the top k·k_factor candidates. k_factor is swept from 1 to 1000 and the baseline gets its best k_factor and nprobe at each recall level.
- **tIVFPQ:** sweeps nprobe and γ. The γ grid includes the p=1 value from `scripts/derive_gamma.py` (NYTimes 0.749, GloVe 0.511 / 0.537, GIST 0.621 = README's 0.62).
- **PQ m:** the paper's (Fig 17) for NYTimes (d/16 = 16) and GIST (d/32 = 30). The paper doesn't name GloVe's m, so we test m=10 (≈d/16 rounded to a divisor of 100) and m=25 (d/4).

## Best QPS at matched recall

| recall ≥ | NYTimes m=16 IVFPQ | NYTimes m=16 tIVFPQ | GloVe m=10 IVFPQ | GloVe m=10 tIVFPQ | GloVe m=25 IVFPQ | GloVe m=25 tIVFPQ | GIST m=30 IVFPQ | GIST m=30 tIVFPQ |
|---|---|---|---|---|---|---|---|---|
| 0.80 | 1,077 | 660 | 2,085 | 1,337 | 3,842 | 3,235 | 727 | 469 |
| 0.90 | 225 | 216 | 585 | 503 | 1,406 | 1,095 | 547 | 357 |
| 0.93 | 117 | **149** | 386 | 309 | 773 | 638 | 472 | 267 |
| **0.95** | — (max 0.948) | **95** | 269 | **309** | **402** | 339 | **362** | 196 |
| 0.97 | — | **69** | 180 | **191** | **401** | 333 | **270** | 149 |
| 0.99 | — | — | — | — | **202** | 172 | **187** | 114 |

NYTimes 0.90+ uses the nprobe ≥ 1024 sweep (`nytimes_m16_hi_*`); the rows below 0.90 use the nprobe ≤ 640 sweep.

## Paper vs ours at 95% recall, k=10

| Dataset | Paper (tIVFPQ vs IVFPQ) | Ours | Verdict |
|---|---|---|---|
| GloVe | **+142%** | m=10: **+15%** (309 vs 269); m=25: **−16%** (339 vs 402) | Direction holds only for coarse PQ, and the margin is about 10× smaller |
| NYTimes | **+88%** | tIVFPQ reaches 0.95 (95 QPS); IVFPQ cannot (max 0.948 even with 10,000 reranks). At 0.93: **+27%** | Partially holds |
| GIST | **+9%** | **−46%** (196 vs 362) | Does not hold |

The NYTimes m sweep (8, 16, 32, 64; `nytimes_m*_*.csv`) agrees. Below about 0.85 recall IVFPQ is faster at every m. tIVFPQ is ahead only at the high-recall end that a reranked IVFPQ struggles to reach.

## Interpretation
- **tIVFPQ's advantage is at the high-recall end with coarse PQ.** Coarse codes mean the baseline needs a very deep rerank (large k′) to reach high recall. tIVFPQ instead skips candidates by its lower bound and needs no k′. That matches the paper's own argument ("eliminating the need to pre-define k′").
- **At moderate recall, or with finer PQ, a tuned rerank wins.** A few hundred exact reranks are cheaper than tIVFPQ's per-candidate lower-bound work plus its exact distances.
- **Likely reasons our margins are smaller than the paper's:**
  1. The baseline's k′ is tuned per recall level here; the paper's is unreported ("default settings").
  2. AVX2 here vs AVX-512 on the paper's machine.
  3. Possibly different FAISS versions.
