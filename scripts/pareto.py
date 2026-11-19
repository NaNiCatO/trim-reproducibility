"""Compare methods at matched recall using each method's QPS-recall Pareto frontier.

For every CSV, all rows (every parameter combo) are pooled; for each recall
target we take the best QPS among configs reaching that recall. This is fair to
baselines with extra knobs (e.g. IVFPQ's rerank factor): each gets its best
setting at each recall level.

Usage: python scripts/pareto.py results/diag_ivfpq/*.csv [--targets 0.8 0.9 0.95]
"""
import argparse
import pathlib

import pandas as pd


def best_qps(df: pd.DataFrame, target: float):
    ok = df[df["recall"] >= target]
    if ok.empty:
        return None, None
    row = ok.loc[ok["QPS"].idxmax()]
    knobs = {c: row[c] for c in ("nprobe", "k_factor", "gamma", "ef") if c in row and pd.notna(row[c])}
    return row["QPS"], knobs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csvs", nargs="+")
    ap.add_argument("--targets", nargs="+", type=float, default=[0.7, 0.75, 0.8, 0.85, 0.9, 0.95])
    args = ap.parse_args()

    rows = []
    for path in args.csvs:
        df = pd.read_csv(path)
        name = pathlib.Path(path).stem
        for t in args.targets:
            qps, knobs = best_qps(df, t)
            rows.append({"run": name, "recall>=": t, "best_QPS": qps,
                         "max_recall": df["recall"].max(), "config": knobs})
    out = pd.DataFrame(rows)
    pd.set_option("display.width", 200, "display.max_colwidth", 80)
    print(out.pivot(index="recall>=", columns="run", values="best_QPS").round(0).to_string())
    print()
    print(out.groupby("run")["max_recall"].first().to_string())
    print()
    for _, r in out.dropna(subset=["best_QPS"]).iterrows():
        print(f"{r['run']:<28} recall>={r['recall>=']:.2f}  QPS={r['best_QPS']:8.0f}  {r['config']}")


if __name__ == "__main__":
    main()
