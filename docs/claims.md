# Claims checklist

The paper claims we set out to reproduce, with the paper's target and where our answer lives. The verdicts themselves are computed in [results/comparison_table.md](../results/comparison_table.md) by `plots/make_plots.py`.

| # | Paper claim (figure) | Paper's target | Our experiment | Where |
|---|---|---|---|---|
| C1 | Classic TI pruning becomes negligible beyond ~32 dims (Fig 3) | ≈0 pruning above d=32 | Exp 5: synthetic Gaussian sweep over d; γ=0 on real data | `results/exp5_classic_ti_pruning.csv`, `results/exp4/` |
| C2 | tHNSW beats HNSW at 99% recall, k=10 (Fig 8) | GloVe +56%, NYTimes +16%, GIST +91% | Exp 1, 3 trials | `results/repeats/` |
| C3 | tHNSW beats HNSW at 99% recall, k=100 (Fig 8) | GloVe +97%, GIST +88% | Exp 1, 3 trials | `results/repeats/` |
| C4 | tIVFPQ beats IVFPQ at 95% recall, k=10 (Fig 8) | GloVe +142%, NYTimes +88%, GIST +9% | Exp 2 against IVFPQ with its best rerank depth, 3 trials | `results/repeats/`, `results/ivf/` |
| C5 | Pruning ratio up to 99% (Fig 9–10) | up to 99.3% (graph) | Exp 3: pruning ratio and exact vs estimated distance counts at matched recall | `results/exp3/` |
| C6 | γ derived from p (Thm 4–6, Sec 6.5) | NYTimes 0.85 / 0.81, GloVe 0.80 / 0.77 at p = 0.95 / 0.97; GIST 0.62 (README) | `scripts/derive_gamma.py` on our landmarks | `results/gamma/` |
| C7 | Recall at those (p, γ) (Fig 16) | NYTimes 0.977, GloVe 0.97 at p=0.95 | Exp 4: γ sweep at ef = 160 / 640 / 2560 | `results/exp4/` |
| C8 | Disk: I/O −58%, QPS +102% (Fig 12) | — | **Out of scope** (no DiskANN setup on a laptop) | — |
| C9 | IVF at k=100: GloVe +281%, GIST +147% | — | **Out of scope** (time) | — |

Parameters to match (paper Sec 6.1): HNSW M=16, efC=500; landmark PQ m=d/4 (GIST d/8), 8 bits; IVF 4096 lists, m=d/16 (NYTimes) / d/32 (GIST); p=1; single-threaded queries.

Open questions from reading the paper, and how we resolved them:
- **Squared vs. unsquared bound comparisons; how HNSW's upper layers are handled.** Resolved by using the authors' code, which defines both.
- **The IVFPQ baseline's rerank depth k′.** The paper doesn't report it, so we tune it per recall level (docs/modifications.md #12).
- **Which ef / nprobe the γ study uses.** Not stated. The paper's recall values only match at large ef (C7).
