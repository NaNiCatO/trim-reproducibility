# IVF follow-up checks (CMKL-83)

> **QPS comparisons superseded.** The tIVFPQ numbers here were measured with upstream memory leaks; fixing them made tIVFPQ 42–69% faster on NYTimes (docs/modifications.md #13), and the GIST tIVFPQ run was OOM-killed by the same leak. See `results/ivf/` for the corrected rerun. The γ derivation (section 1) is unaffected.

`scripts/ivf_checks.sh` plus an extra baseline sweep with large rerank factors (k_factor 200–1000) appended to the same CSVs. Summary from `scripts/pareto.py`.
Single-threaded, k=10, 4096 IVF lists, 8-bit PQ. NYTimes uses 500 queries; GloVe uses 1,000.

## 1. γ derivation reproduces
`scripts/derive_gamma.py` reuses the authors' `bench/gamma.py`. For tIVFPQ the landmark is the IVFPQ reconstruction (`gamma.txt`).

| Dataset | p=0.95 | p=0.97 | p=1 | Paper |
|---|---|---|---|---|
| NYTimes (m=16) | 0.854 | 0.821 | **0.749** | 0.85 / 0.81 / ≈0.7 ✅ |
| GloVe (m=10) | 0.796 | 0.769 | **0.511** | 0.80 / 0.77 / — ✅ |
| GloVe (m=25) | 0.803 | 0.780 | **0.537** | 0.80 / 0.77 / — ✅ |

## 2. Best QPS at matched recall
IVFPQ gets its best rerank factor (up to 1,000×k) and nprobe at each recall level. tIVFPQ gets its best γ (0.5–0.8 grid plus the derived p=1 value) and nprobe.

| recall ≥ | NYTimes m=16 IVFPQ | NYTimes m=16 tIVFPQ | GloVe m=10 IVFPQ | GloVe m=10 tIVFPQ | GloVe m=25 IVFPQ | GloVe m=25 tIVFPQ |
|---|---|---|---|---|---|---|
| 0.80 | 625* | 491* | 2,310 | 998 | 3,100 | 1,862 |
| 0.90 | 236 | 225 | 677 | 375 | 1,229 | 726 |
| 0.93 | 130 | 161 | 443 | 216 | 695 | 444 |
| **0.95** | — (max 0.948) | **104** | **312** | 216 | **362** | 240 |
| 0.97 | — | 71 | 207 | 117 | 352 | 232 |
| 0.99 | — | — | — | — | 169 | 122 |

\* NYTimes rows start at nprobe=640 here. For lower recall see `results/diag_ivfpq/`.

**At the paper's 95% operating point:**
- NYTimes: tIVFPQ reaches 0.95 (104 QPS). IVFPQ stops at 0.948 even with 10,000 reranks (93 QPS). This is roughly a tie at the edge, not the paper's +88%.
- GloVe: IVFPQ is **1.3–1.5× faster** than tIVFPQ (m=10: 312 vs 216; m=25: 362 vs 240). The paper reports tIVFPQ **+142%**.

## Conclusion for the IVF claim
- The γ theory reproduces.
- The IVF speedup does not reproduce against an IVFPQ baseline whose rerank depth k′ is tuned for each recall level.
- tIVFPQ wins only where a fixed, small k′ prevents the baseline from reaching the target recall (e.g. k′=100 or 200 on GloVe m=10, NYTimes m=16).
- The paper does not report its baseline's k′. Its "eliminates the need to pre-define k′" is the honest form of the advantage: tIVFPQ reaches high recall with one knob (nprobe) and needs no k′ tuning.
- Pruning ratios stay below the paper's "up to 99%" at the γ that keeps recall high. tIVFPQ still computes hundreds to thousands of exact distances per query.

Possible remaining causes, which we can't separate without the authors' exact baseline setup:
- the baseline library and settings (paper: "default settings in the benchmark", i.e. Fudist)
- AVX-512 on their machine vs AVX2 on ours. TRIM's batched lower-bound kernels may benefit more from AVX-512 than FAISS's PQ scan does.
