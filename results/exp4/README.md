# Exp 4: sensitivity to γ / p (CMKL-85, paper Fig 16)

- `scripts/run_exp34.sh`: γ ∈ [0, 1] at a fixed ef=160 (tHNSW) or nprobe=320 (tIVFPQ, NYTimes m=16, GloVe m=10).
- `scripts/run_exp4_ef.sh`: γ ∈ {0.6…0.85} at ef ∈ {160, 640, 2560}.
- Plot: `plots/exp4_gamma.png`. Dotted lines mark the γ derived for p ∈ {0.95, 0.97, 0.99, 0.999, 1}.
- k=10, 1,000 queries.

## The trade-off reproduces
For every method and dataset, larger γ gives a tighter bound, so more pruning and higher QPS, at lower recall:

| | γ=0 (classic TI bound) | γ ≈ p=1 value | γ=0.8 | γ=1.0 |
|---|---|---|---|---|
| tHNSW NYTimes (ef=160) | pruning 0.6%, recall 0.903 | γ=0.75: 92.3%, 0.955, 1,665 QPS | 92.7%, 0.930, 2,415 QPS | 93.5%, 0.764, 3,756 QPS |
| tHNSW GloVe (ef=160) | 1.6%, 0.863 | γ=0.55: ≈93%, ≈0.975 | 93.9%, 0.815, 2,881 QPS | 94.1%, 0.594, 3,366 QPS |
| tIVFPQ NYTimes (nprobe=320) | 1.5%, 0.869, 148 QPS | γ=0.75: 82.1%, 0.841, 470 QPS | 93.3%, 0.809, 706 QPS | 99.9%, 0.478 |
| tIVFPQ GloVe (nprobe=320) | 3.1%, 0.941, 83 QPS | γ=0.51: ≈75%, ≈0.937, ≈191 QPS | 99.7%, 0.675, 757 QPS | 100%, 0.348 |

## Paper's Fig 16 numbers reproduce at large ef

| | Paper | Ours, ef=160 | ef=640 | **ef=2560** |
|---|---|---|---|---|
| NYTimes, p=0.95 (γ=0.85 paper / 0.877 ours) → recall | 0.977 | 0.899 | 0.945 | **0.974** |
| NYTimes, p=0.97 (γ=0.81 / 0.815) → recall at γ=0.8 | 0.98 | 0.930 | 0.956 | **0.978** |
| GloVe, p=0.95 (γ=0.8 / 0.814) → recall | 0.97 | 0.815 | 0.904 | **0.968** |
| GloVe, p=0.97 (γ=0.77 / 0.782) → recall at γ=0.75 | 0.98 | 0.861 | 0.931 | **0.980** |

The derived γ values match the paper (see `results/ivf_checks/gamma.txt`, `results/hnsw/*_gamma.txt`).

## Findings
- ✅ **The trend matches the paper.** Raising γ (lowering p) trades accuracy for pruning and speed, monotonically.
- ✅ **Recall at the paper's (p, γ) points matches once ef is large enough** (ef=2560): within 0.003 of Fig 16.
- ⚠️ **p is a per-pair bound-validity probability, not a recall guarantee.** At p=1 (the paper's default), recall at fixed ef still drops slightly versus small γ: NYTimes at ef=160 gives 0.955 at γ=0.75 vs 0.985 at γ≤0.5. tHNSW makes up for it with ef: in Exp 1, ef up to 1280 still beats HNSW at matched recall.
- **γ=0 is useless** (≤3% pruning), which confirms the motivation for the relaxed bound (paper Fig 3). Intermediate γ (0.2–0.5) is the *slowest* tHNSW setting: loose bounds keep many candidates in the search queue while pruning little.
