# Diagnostic: tIVFPQ vs IVFPQ on NYTimes (CMKL-83)

> **Superseded.** These tIVFPQ numbers were measured with upstream memory leaks; fixing them made tIVFPQ 42–69% faster on NYTimes (docs/modifications.md #13). See `results/ivf/` for the corrected rerun. Kept for the record.

`scripts/diag_ivfpq.sh` → these CSVs; `scripts/pareto.py` → table below.
NYTimes (290K×256), k=10, 1,000 queries, single-threaded (`OMP_NUM_THREADS=1`), 4096 IVF lists, 8-bit PQ.
- IVFPQ baseline: sweep nprobe ∈ {10…640} × rerank factor k_factor ∈ {1,2,5,10,20,50,100}, keeping its best config at each recall level.
- tIVFPQ: sweep nprobe × γ ∈ {0.5, 0.6, 0.7, 0.8}.

## Best QPS at matched recall

| recall ≥ | IVFPQ m=8 | tIVFPQ m=8 | IVFPQ m=16 | **tIVFPQ m=16** (paper's m) | IVFPQ m=32 | tIVFPQ m=32 | IVFPQ m=64 | tIVFPQ m=64 |
|---|---|---|---|---|---|---|---|---|
| 0.70 | 2,880 | 2,992 | 3,544 | 2,355 | 4,587 | 2,372 | 4,448 | 2,555 |
| 0.75 | 1,470 | 1,264 | 2,033 | 1,089 | 2,502 | 1,165 | 2,081 | 1,225 |
| 0.80 | — | 463 | 875 | 509 | 1,044 | 591 | 1,235 | 679 |
| 0.85 | — | 273 | — | 266 | 465 | 272 | 375 | 311 |
| 0.90 | — | 113 | — | 107 | — | 151 | 197 | 171 |
| 0.95 | — | — | — | — | — | — | — | — |
| max recall | 0.80 | 0.91 | 0.84 | 0.91 | 0.89 | 0.91 | 0.91 | 0.91 |

## Findings
1. **The paper's NYTimes IVF claim (+88% QPS at 95% recall) does not reproduce here.** Wherever both methods reach the same recall, IVFPQ with a tuned rerank is 1.1–2× faster than tIVFPQ, at every m. tIVFPQ wins only above the recall the baseline can reach at all: m=8 above 0.80, m=16 above 0.84.
2. **Neither method reaches 95% recall by nprobe=640** (15% of lists). Recall is bounded by how many lists are probed, and tIVFPQ is close to "exact search inside the probed lists". The paper's 95% operating point needs larger nprobe.
3. **The pruning ratio is far below the paper's.** At m=16 and γ=0.7 it is 48–73%, so tIVFPQ still computes 650–17,000 exact distances per query. γ=0.8 prunes 68–96% but lowers recall (0.84 vs 0.89 at nprobe=640). This matches the paper's own warning that γ=0.8 overestimates on NYTimes.
4. **The baseline's strength decides the result.** The paper says only that baselines "follow the default settings in the benchmark" (Fudist) and does not give the rerank count k′. With k′ tuned per recall level, IVFPQ is hard to beat on NYTimes. A no-rerank or fixed small-k′ baseline would stop at low recall, and tIVFPQ would "win" above that.
5. **Threading.** `bench.py` sets `OMP_NUM_THREADS=1` only after importing faiss, which has no effect. The default of about 39 OpenMP threads slowed single-query search: at nprobe=20, IVFPQ +20% and tIVFPQ +76% once fixed. All scripts now export it before Python starts. The smoke-test numbers were measured before this fix.

## Not yet checked
- nprobe above 640 (1024–4096) to reach the 95% operating point
- γ derived with `bench/gamma.py` at p=1, instead of the grid
- GloVe, where the paper reports its largest IVF gain (+142%)
