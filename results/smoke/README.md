# Smoke test: NYTimes (2026-11-19)

Produced by `scripts/smoke_test.sh`: NYTimes 290K×256, k=10, 1,000 queries, single query at a time.
Its purpose is to prove the pipeline works end to end. These are **not** final results: γ is not derived per dataset, the sweeps are short, and there is one run each.

| Method | Settings | CSV |
|---|---|---|
| HNSW (plain hnswlib) | M=16, efC=500, ef 10–640 | `nytimes_HNSW_k10.csv` |
| tHNSW | same graph + PQ 64×8 landmarks, γ=0.7, batch DCO | `nytimes_tHNSW_k10.csv` |
| IVFPQ | 4096 lists, PQ 64×8, rerank top k·10 exactly, nprobe 5–80 | `nytimes_IVFPQ_k10.csv` |
| tIVFPQ | same index, γ=0.7, k_factor 0 | `nytimes_tIVFPQ_k10.csv` |

Build times: HNSW graph 83 s, PQ landmarks ~37 s, IVFPQ 259 s. Peak memory is at most 1.7 GB.

## Observations
1. **tHNSW beats HNSW at matched recall.** HNSW reaches recall 0.946 at 587 QPS (ef=640). tHNSW reaches 0.963 at 1,206 QPS (ef=10), so it is about 2× faster at higher recall. Its pruning ratio is 79–94%, against the paper's "up to 99%".
2. **`ef` does not mean the same thing in the two HNSW methods.** tHNSW's search queue is unbounded and ordered by lower bound (paper Alg. 1), so even ef=10 gives about 0.96 recall. Compare them only as QPS vs. recall curves.
3. **tIVFPQ is slower than IVFPQ here**, which contradicts the paper's +88% on NYTimes. At the same nprobe the two reach the same recall, so recall is limited by nprobe. The baseline does only 100 exact reranks, while tIVFPQ does 170–520 exact distances. Both also stop at about 0.80 recall, far from the paper's 95% target. To check in Exp 2 (CMKL-83):
   - the paper's exact IVFPQ baseline setup: refine factor, and whether there is a rerank at all
   - an nprobe range wide enough to reach 95% recall
   - the PQ `m` (README uses m=30 for GIST, d/32, not d/4)
4. NYTimes is hard. Neither HNSW method reaches 99% recall by ef=640; the paper's 99% target needs a larger ef.
