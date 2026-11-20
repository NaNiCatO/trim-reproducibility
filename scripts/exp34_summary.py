"""Summarise Exp 3 (distance computations / pruning) and Exp 4 (gamma sensitivity).

Exp 3, graph: per-query counts at matched recall@10, interpolated along ef
(recall is monotone in ef for a fixed method):
  HNSW exact distances  <- results/exp3/<ds>_k10_HNSWcount.csv (exact-DCO count run)
  tHNSW bound evals (total) / exact distances (actual) / pruning
                        <- results/hnsw/<ds>_k10_tHNSW.csv
Exp 3, IVF: counts of the cheapest Pareto-frontier config reaching the target
  (results/ivf/*.csv); IVFPQ's exact count is its rerank depth k*k_factor.
Exp 4: gamma vs recall / QPS / pruning (results/exp4/*_gamma.csv), with the
  gamma derived for p in {0.95, 0.97, 0.99, 1} marked.

Writes plots/exp3_distance_computations.png, plots/exp4_gamma.png and prints
markdown tables. Usage: python scripts/exp34_summary.py
"""
import pathlib
import re

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
RES, PLOTS = ROOT / "results", ROOT / "plots"
PLOTS.mkdir(exist_ok=True)
DATASETS = ["nytimes", "glove", "gist"]
TARGETS = [0.95, 0.98, 0.99]


def interp_at(df, target, col):
    """Interpolate `col` at recall=target along increasing recall (log scale)."""
    d = df.sort_values("recall")
    if target > d["recall"].max() or target < d["recall"].min():
        return np.nan
    return float(np.exp(np.interp(target, d["recall"], np.log(d[col].clip(lower=1e-9)))))


def exp3_graph():
    rows = []
    for ds in DATASETS:
        base = pd.read_csv(RES / f"exp3/{ds}_k10_HNSWcount.csv")
        trim = pd.read_csv(RES / f"hnsw/{ds}_k10_tHNSW.csv")
        for t in TARGETS:
            rows.append({
                "dataset": ds, "recall": t,
                "HNSW exact": interp_at(base, t, "total_distance_computation"),
                "tHNSW bounds": interp_at(trim, t, "total_distance_computation"),
                "tHNSW exact": interp_at(trim, t, "actual_distance_computation"),
                "tHNSW pruning": interp_at(trim, t, "pruning_ratio"),
            })
    df = pd.DataFrame(rows)
    df["exact reduction"] = 1 - df["tHNSW exact"] / df["HNSW exact"]
    return df


def cheapest_frontier(df, target):
    ok = df[df["recall"] >= target]
    return None if ok.empty else ok.loc[ok["QPS"].idxmax()]


def exp3_ivf():
    rows = []
    for name in ["nytimes_m16_hi", "glove_m10", "glove_m25", "gist_m30"]:
        b = pd.read_csv(RES / f"ivf/{name}_IVFPQ.csv")
        t = pd.read_csv(RES / f"ivf/{name}_tIVFPQ.csv")
        for tgt in [0.93, 0.95, 0.97]:
            rb, rt = cheapest_frontier(b, tgt), cheapest_frontier(t, tgt)
            rows.append({
                "index": name, "recall": tgt,
                "IVFPQ exact (rerank)": None if rb is None else rb["actual_distance_computation"],
                "tIVFPQ bounds": None if rt is None else rt["total_distance_computation"],
                "tIVFPQ exact": None if rt is None else rt["actual_distance_computation"],
                "tIVFPQ pruning": None if rt is None else rt["pruning_ratio"],
            })
    return pd.DataFrame(rows)


def derived_gammas(path):
    out = {}
    if path.exists():
        for line in path.read_text().splitlines():
            m = re.match(r"\s*p=([\d.]+)\s+gamma=([\d.]+)", line)
            if m:
                out[float(m.group(1))] = float(m.group(2))
    return out


def exp4():
    specs = [("nytimes", "tHNSW", RES / "hnsw/nytimes_gamma.txt"),
             ("glove", "tHNSW", RES / "hnsw/glove_gamma.txt"),
             ("nytimes", "tIVFPQ", None), ("glove", "tIVFPQ", None)]
    ivf_gamma = {}  # from results/ivf_checks/gamma.txt blocks
    txt = (RES / "ivf_checks/gamma.txt").read_text().split("index=")
    for block in txt[1:]:
        key = block.split()[0]
        ivf_gamma[key] = derived_gammas_from_text(block)
    fig, axes = plt.subplots(2, 4, figsize=(16, 6.5), sharex=True)
    tables = []
    for j, (ds, method, gpath) in enumerate(specs):
        df = pd.read_csv(RES / f"exp4/{ds}_{method}_gamma.csv").sort_values("gamma")
        gam = derived_gammas(gpath) if gpath else ivf_gamma.get(
            "nytimes_ivfpq4096x16.bin" if ds == "nytimes" else "glove_ivfpq4096x10.bin", {})
        tables.append((ds, method, df, gam))
        ax1, ax2 = axes[0, j], axes[1, j]
        ax1.plot(df["gamma"], df["recall"], "o-", label="recall@10")
        ax1.plot(df["gamma"], df["pruning_ratio"], "s--", label="pruning ratio")
        ax2.plot(df["gamma"], df["QPS"], "^-", color="tab:green")
        for p, g in sorted(gam.items()):
            for ax in (ax1, ax2):
                ax.axvline(g, color="grey", lw=0.8, ls=":")
            ax1.text(g, 0.02, f"p={p:g}", rotation=90, fontsize=7, va="bottom", ha="right", color="grey")
        ax1.set_title(f"{method} – {ds}")
        ax1.set_ylim(0, 1.02)
        ax2.set_xlabel("γ")
        if j == 0:
            ax1.set_ylabel("ratio")
            ax2.set_ylabel("QPS")
            ax1.legend(loc="lower left", fontsize=8)
    fig.suptitle("Exp 4: effect of γ (fixed ef=160 / nprobe=320, k=10); dotted lines = γ derived for p")
    fig.tight_layout()
    fig.savefig(PLOTS / "exp4_gamma.png", dpi=150)
    return tables


def derived_gammas_from_text(text):
    out = {}
    for m in re.finditer(r"p=([\d.]+)\s+gamma=([\d.]+)", text):
        out[float(m.group(1))] = float(m.group(2))
    return out


def plot_exp3(g):
    sub = g[g["recall"] == 0.98]  # tHNSW never runs below ~0.96 recall on GloVe
    x = np.arange(len(sub))
    fig, ax = plt.subplots(figsize=(7, 4))
    ax.bar(x - 0.27, sub["HNSW exact"], 0.27, label="HNSW: exact distances")
    ax.bar(x, sub["tHNSW bounds"], 0.27, label="tHNSW: lower-bound evaluations")
    ax.bar(x + 0.27, sub["tHNSW exact"], 0.27, label="tHNSW: exact distances")
    ax.set_xticks(x, sub["dataset"])
    ax.set_yscale("log")
    ax.set_ylabel("per query (log)")
    ax.set_title("Exp 3: distance computations per query at recall@10 = 0.98")
    ax.legend(fontsize=8)
    fig.tight_layout()
    fig.savefig(PLOTS / "exp3_distance_computations.png", dpi=150)


def main():
    pd.set_option("display.width", 200)
    g = exp3_graph()
    print("## Exp 3 – graph (per query, recall@10 interpolated)\n")
    print(g.round(3).to_markdown(index=False))
    plot_exp3(g)
    print("\n## Exp 3 – IVF (cheapest frontier config reaching recall)\n")
    print(exp3_ivf().round(3).to_markdown(index=False))
    print("\n## Exp 4 – gamma sweep\n")
    for ds, method, df, gam in exp4():
        print(f"### {method} {ds}  derived: " + ", ".join(f"p={p:g}→γ={v:.3f}" for p, v in sorted(gam.items())))
        print(df[["gamma", "recall", "QPS", "pruning_ratio", "actual_distance_computation"]].round(4).to_markdown(index=False))
        print()
    print("plots:", PLOTS / "exp3_distance_computations.png", PLOTS / "exp4_gamma.png")


if __name__ == "__main__":
    main()
