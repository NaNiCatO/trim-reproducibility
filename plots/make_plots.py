"""Regenerate every report figure and the paper-vs-ours table from results/ (CMKL-88).

  plots/fig1_graph_qps_recall.png   Exp 1: tHNSW vs hnswlib, QPS–recall (3 trials)
  plots/fig2_ivf_qps_recall.png     Exp 2: tIVFPQ vs IVFPQ (best rerank), QPS–recall (3 trials)
  plots/exp3_distance_computations.png, plots/exp4_gamma.png   via scripts/exp34_summary.py
  plots/fig5_classic_ti_pruning.png Exp 5 (paper Fig 3): classic triangle-inequality
                                    pruning vs dimension, synthetic Gaussian data
  results/comparison_table.md       paper claim vs our result, with verdicts

Usage (from the repo root, in the venv): python plots/make_plots.py
"""
import pathlib
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from pareto import frontier  # noqa: E402
import exp34_summary  # noqa: E402

RES, PLOTS = ROOT / "results", ROOT / "plots"
TRIALS = sorted((RES / "repeats").glob("trial*"))
C_BASE, C_TRIM = "#1f77b4", "#d62728"


def curve(ax, stem, color, label):
    for i, tr in enumerate(TRIALS):
        f = tr / f"{stem}.csv"
        if not f.exists():
            continue
        fr = frontier(pd.read_csv(f))
        ax.plot(fr["recall"], fr["QPS"], "-o", ms=2.5, lw=1.2, alpha=0.75,
                color=color, label=label if i == 0 else None)


def fig1():
    fig, axes = plt.subplots(2, 3, figsize=(13, 7))
    for j, ds in enumerate(["nytimes", "glove", "gist"]):
        for i, k in enumerate([10, 100]):
            ax = axes[i, j]
            curve(ax, f"hnsw/{ds}_k{k}_HNSW", C_BASE, "HNSW (hnswlib)")
            curve(ax, f"hnsw/{ds}_k{k}_tHNSW", C_TRIM, "tHNSW (TRIM, p=1)")
            ax.set_yscale("log")
            ax.set_xlim(0.85, 1.0)
            ax.axvline(0.99, color="grey", ls=":", lw=0.8)
            ax.set_title(f"{ds}, recall@{k}")
            ax.set_xlabel(f"recall@{k}")
            if j == 0:
                ax.set_ylabel("QPS (log)")
            ax.grid(alpha=0.3, which="both")
    axes[0, 0].legend(fontsize=8)
    fig.suptitle("Exp 1: graph search, same HNSW graph (M=16, efC=500); 3 trials, single thread")
    fig.tight_layout()
    fig.savefig(PLOTS / "fig1_graph_qps_recall.png", dpi=150)
    plt.close(fig)


def fig2():
    specs = [("NYTimes m=16", ["ivf/nytimes_m16", "ivf/nytimes_m16_hi"]),
             ("GloVe m=10", ["ivf/glove_m10"]), ("GloVe m=25", ["ivf/glove_m25"]),
             ("GIST m=30", ["ivf/gist_m30"])]
    fig, axes = plt.subplots(1, 4, figsize=(16, 4))
    for ax, (title, stems) in zip(axes, specs):
        for method, color, label in (("IVFPQ", C_BASE, "IVFPQ (best rerank k′)"),
                                     ("tIVFPQ", C_TRIM, "tIVFPQ (TRIM)")):
            for t, tr in enumerate(TRIALS):
                # pool the low- and high-nprobe sweeps into one frontier per trial
                parts = [pd.read_csv(tr / f"{s}_{method}.csv") for s in stems
                         if (tr / f"{s}_{method}.csv").exists()]
                if not parts:
                    continue
                fr = frontier(pd.concat(parts, ignore_index=True))
                ax.plot(fr["recall"], fr["QPS"], "-o", ms=2.5, lw=1.2, alpha=0.75, color=color,
                        label=label if t == 0 else None)
        ax.set_yscale("log")
        ax.set_xlim(0.7, 1.0)
        ax.axvline(0.95, color="grey", ls=":", lw=0.8)
        ax.set_title(title)
        ax.set_xlabel("recall@10")
        ax.grid(alpha=0.3, which="both")
    axes[0].set_ylabel("QPS (log)")
    axes[0].legend(fontsize=8)
    fig.suptitle("Exp 2: IVF search (4096 lists, 8-bit PQ); baseline gets its best rerank depth per recall; 3 trials")
    fig.tight_layout()
    fig.savefig(PLOTS / "fig2_ivf_qps_recall.png", dpi=150)
    plt.close(fig)


def fig5(n=20000, nq=100, k=10, n_landmarks=16, seed=0):
    """Paper Fig 3: classic TI lower bound max_l |d(l,q)-d(l,x)| vs dimension.
    Pruning ratio = share of points whose bound already exceeds the true k-th NN distance."""
    rng = np.random.default_rng(seed)
    dims = [2, 4, 8, 16, 32, 64, 128, 256, 512]
    ratios = []
    for d in dims:
        X = rng.standard_normal((n, d)).astype(np.float32)
        Q = rng.standard_normal((nq, d)).astype(np.float32)
        L = X[rng.choice(n, n_landmarks, replace=False)]
        dXL = np.linalg.norm(X[:, None, :] - L[None], axis=2)            # n x L
        pr = []
        for q in Q:
            dq = np.linalg.norm(X - q, axis=1)
            kth = np.partition(dq, k)[k]
            dQL = np.linalg.norm(L - q, axis=1)
            lb = np.abs(dXL - dQL[None]).max(axis=1)
            pr.append(np.mean(lb > kth))
        ratios.append(float(np.mean(pr)))
    fig, ax = plt.subplots(figsize=(6, 3.6))
    ax.plot(dims, ratios, "-o", color=C_TRIM)
    ax.set_xscale("log", base=2)
    ax.set_xlabel("dimension d")
    ax.set_ylabel("pruning ratio")
    ax.set_ylim(0, 1.02)
    ax.axvline(32, color="grey", ls=":", lw=0.8)
    ax.set_title(f"Exp 5: classic TI-bound pruning vs dimension\n"
                 f"(Gaussian, n={n:,}, {n_landmarks} landmarks, k={k})", fontsize=10)
    ax.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(PLOTS / "fig5_classic_ti_pruning.png", dpi=150)
    plt.close(fig)
    pd.DataFrame({"dim": dims, "pruning_ratio": ratios}).to_csv(RES / "exp5_classic_ti_pruning.csv", index=False)
    return dict(zip(dims, ratios))


def speed(summary, setting, recall):
    r = summary[(summary.setting == setting) & (np.isclose(summary.recall, recall))]
    if r.empty or np.isnan(r.speedup_mean.iloc[0]):
        return None
    return r.speedup_mean.iloc[0], r.speedup_std.iloc[0]


def pct(sp):
    if sp is None:
        return "—"
    m, s = sp
    return f"{(m - 1) * 100:+.0f}% (×{m:.2f} ± {s:.2f})"


# ---- verdict rules (applied to measured values; nothing below is hand-written) ----
HOLDS, PARTIAL, FAILS, REACH = "✅ holds", "⚠️ partially", "❌ does not hold", "⚠️ reach only"


def speedup_verdict(sp, paper_gain):
    """holds: we see at least half the paper's gain; partially: >=10% faster; else fails."""
    if sp is None:
        return FAILS
    m = sp[0]
    if m >= 1 + 0.5 * paper_gain:
        return HOLDS
    return PARTIAL if m >= 1.10 else FAILS


def close_verdict(ours, paper, tol):
    return HOLDS if all(abs(o - p) <= tol for o, p in zip(ours, paper)) else FAILS


def fig16_recall(ds, gamma, ef):
    df = pd.read_csv(RES / f"exp4/{ds}_tHNSW_gamma_ef.csv")
    row = df[(df.ef == ef)].iloc[(df[df.ef == ef].gamma - gamma).abs().argmin()]
    return float(row.recall)


def table(fig5_ratios):
    s = pd.read_csv(RES / "repeats/summary.csv")
    g = exp34_summary.exp3_graph()
    ivf_counts = exp34_summary.exp3_ivf()
    G = exp34_summary.gammas_for
    nyt, glv10, glv25, gist = (G("nytimes_ivfpq4096x16"), G("glove_ivfpq4096x10"),
                               G("glove_ivfpq4096x25"), G("gist_ivfpq4096x30"))
    rows = []

    # Graph speedups (paper gain at 99% recall)
    for ds, label, k, gain in [("gist", "GIST", 10, 0.91), ("glove", "GloVe", 10, 0.56),
                               ("gist", "GIST", 100, 0.88), ("glove", "GloVe", 100, 0.97)]:
        sp = speed(s, f"{ds} k={k}", 0.99)
        rows.append(("Graph", f"tHNSW vs HNSW, {label} k={k}, 99% recall", f"+{gain:.0%}", pct(sp),
                     speedup_verdict(sp, gain)))
    sp = speed(s, "nytimes k=10", 0.99) or speed(s, "nytimes k=10", 0.98)
    at = "0.99" if speed(s, "nytimes k=10", 0.99) else "0.98 (0.99 unreachable for both)"
    rows.insert(2, ("Graph", "tHNSW vs HNSW, NYTimes k=10, 99% recall", "+16%", f"{pct(sp)} at {at}",
                    speedup_verdict(sp, 0.16) + ("" if at == "0.99" else " (direction, at 0.98)")))

    # IVF speedups (paper gain at 95% recall)
    sp10, sp25 = speed(s, "GloVe m=10", 0.95), speed(s, "GloVe m=25", 0.95)
    best = max([x for x in (sp10, sp25) if x], key=lambda x: x[0], default=None)
    rows.append(("IVF", "tIVFPQ vs IVFPQ, GloVe, 95% recall", "+142%",
                 f"m=10: {pct(sp10)}; m=25: {pct(sp25)}", speedup_verdict(best, 1.42)))
    nyt_rows = s[s.setting == "NYTimes m=16 (hi nprobe)"]
    base_reaches = nyt_rows[np.isclose(nyt_rows.recall, 0.95)]["baseline QPS"].iloc[0] != "—"
    sp = speed(s, "NYTimes m=16 (hi nprobe)", 0.95)
    if not base_reaches:
        rows.append(("IVF", "tIVFPQ vs IVFPQ, NYTimes, 95% recall", "+88%",
                     f"only tIVFPQ reaches 0.95; at 0.93: {pct(speed(s, 'NYTimes m=16 (hi nprobe)', 0.93))}", REACH))
    else:
        rows.append(("IVF", "tIVFPQ vs IVFPQ, NYTimes, 95% recall", "+88%", pct(sp), speedup_verdict(sp, 0.88)))
    sp = speed(s, "GIST m=30", 0.95)
    rows.append(("IVF", "tIVFPQ vs IVFPQ, GIST, 95% recall", "+9%", pct(sp), speedup_verdict(sp, 0.09)))

    # Mechanism
    lo, hi = g["tHNSW pruning"].min(), g["tHNSW pruning"].max()
    rows.append(("Mechanism", "Pruning ratio (graph)", "up to 99.3%",
                 f"{lo:.1%}–{hi:.1%}; {g['exact reduction'].min():.0%}–{g['exact reduction'].max():.0%} "
                 "fewer exact distances than HNSW",
                 HOLDS if hi >= 0.9 else PARTIAL))
    ivf_best = ivf_counts.loc[ivf_counts["tIVFPQ pruning"].astype(float).idxmax()]
    rows.append(("Mechanism", "Pruning ratio (IVF)", "up to 99%",
                 f"up to {float(ivf_best['tIVFPQ pruning']):.1%} ({ivf_best['index']})",
                 HOLDS if float(ivf_best["tIVFPQ pruning"]) >= 0.95 else PARTIAL))

    # Theory: gamma from p, and recall at (p, gamma)
    ours = [nyt[0.95], nyt[0.97], glv10[0.95], glv10[0.97]]
    rows.append(("Theory", "γ derived from p (Thm 4–6)", "NYTimes 0.85/0.81, GloVe 0.80/0.77 at p=0.95/0.97",
                 f"NYTimes {nyt[0.95]:.3f}/{nyt[0.97]:.3f}, GloVe {glv10[0.95]:.3f}/{glv10[0.97]:.3f} "
                 f"(m=25: {glv25[0.95]:.3f}/{glv25[0.97]:.3f}); GIST p=1: {gist[1.0]:.3f} vs README 0.62",
                 close_verdict(ours + [gist[1.0]], [0.85, 0.81, 0.80, 0.77, 0.62], 0.02)))
    r_nyt, r_glv = fig16_recall("nytimes", 0.85, 2560), fig16_recall("glove", 0.80, 2560)
    s_nyt, s_glv = fig16_recall("nytimes", 0.85, 160), fig16_recall("glove", 0.80, 160)
    v = close_verdict([r_nyt, r_glv], [0.977, 0.97], 0.01)
    rows.append(("Theory", "Recall at (p, γ) (Fig 16)", "NYTimes 0.977, GloVe 0.97 at p=0.95",
                 f"{r_nyt:.3f} / {r_glv:.3f} at ef=2560 ({s_nyt:.3f} / {s_glv:.3f} at ef=160)",
                 v + (" at large ef" if v == HOLDS else "")))

    # Motivation (paper Fig 3)
    real0 = max(float(pd.read_csv(RES / f"exp4/{ds}_tHNSW_gamma.csv").query("gamma == 0").pruning_ratio.iloc[0])
                for ds in ("nytimes", "glove"))
    rows.append(("Motivation", "Classic TI pruning collapses beyond ~32 dims (Fig 3)", "negligible beyond 32-d",
                 f"synthetic: {fig5_ratios[8]:.0%} at d=8, {fig5_ratios[32]:.1%} at d=32, "
                 f"{fig5_ratios[128]:.1%} at d=128; real data with γ=0: {real0:.1%}",
                 HOLDS if fig5_ratios[32] < 0.05 and real0 < 0.05 else FAILS))
    md = ["# Paper vs ours: TRIM reproduction summary", "",
          "Speedups are mean ± std over 3 trials (`results/repeats/summary.csv`); "
          "QPS interpolated along each method's Pareto frontier. Generated by `plots/make_plots.py`; "
          "every cell and verdict is computed from `results/`.", "",
          "Verdict rules: speedups *holds* if we measure at least half the paper's gain, *partially* if "
          "≥10% faster, else *does not hold*; *reach only* = only TRIM attains that recall; theory values "
          "*hold* within ±0.02 (γ) / ±0.01 (recall).", "",
          "| Area | Claim | Paper | Ours | Verdict |", "|---|---|---|---|---|"]
    md += [f"| {a} | {c} | {p} | {o} | {v} |" for a, c, p, o, v in rows]
    (RES / "comparison_table.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print("\n".join(md))


def main():
    fig1()
    fig2()
    exp34_summary.plot_exp3(exp34_summary.exp3_graph())
    exp34_summary.exp4()
    r5 = fig5()
    table(r5)
    print("\nfigures:", sorted(p.name for p in PLOTS.glob("*.png")))


if __name__ == "__main__":
    main()
