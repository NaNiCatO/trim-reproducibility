"""Compare methods at matched recall using each method's QPS-recall Pareto frontier.

For every CSV, all rows (every parameter combo) are pooled and reduced to the
Pareto frontier (no other config has both higher recall and higher QPS). This
is fair to baselines with extra knobs (e.g. IVFPQ's rerank factor): each gets
its best setting at each recall level.

QPS at a recall target is interpolated (log-QPS linear in recall) between the
two frontier points that bracket it, so coarse parameter grids don't penalise
a method whose next grid point overshoots the target. --step uses the old rule
(best QPS among configs with recall >= target). Targets above a method's max
recall are reported as missing, never extrapolated.

Usage: python scripts/pareto.py results/ivf/*.csv [--targets 0.9 0.95] [--step]
"""
import argparse
import math
import pathlib

import pandas as pd


def frontier(df: pd.DataFrame) -> pd.DataFrame:
    d = df.sort_values(["recall", "QPS"], ascending=[False, False])
    keep, best = [], -1.0
    for idx, row in d.iterrows():
        if row["QPS"] > best:
            keep.append(idx)
            best = row["QPS"]
    return df.loc[keep].sort_values("recall")


def knobs_of(row):
    return {c: row[c] for c in ("nprobe", "k_factor", "gamma", "ef") if c in row and pd.notna(row[c])}


def best_qps(df: pd.DataFrame, target: float, step: bool = False):
    ok = df[df["recall"] >= target]
    if ok.empty:
        return None, None
    row = ok.loc[ok["QPS"].idxmax()]
    if step:
        return row["QPS"], knobs_of(row)
    f = frontier(df)
    hi = f[f["recall"] >= target].iloc[0]          # cheapest frontier point reaching target
    lo = f[f["recall"] < target]
    if lo.empty or hi["recall"] == target:
        return hi["QPS"], knobs_of(hi)
    lo = lo.iloc[-1]
    t = (target - lo["recall"]) / (hi["recall"] - lo["recall"])
    qps = math.exp(math.log(lo["QPS"]) + t * (math.log(hi["QPS"]) - math.log(lo["QPS"])))
    return qps, {"interp": f"{knobs_of(lo)} -> {knobs_of(hi)}"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csvs", nargs="+")
    ap.add_argument("--targets", nargs="+", type=float, default=[0.7, 0.75, 0.8, 0.85, 0.9, 0.95])
    ap.add_argument("--step", action="store_true", help="no interpolation (best config with recall >= target)")
    args = ap.parse_args()

    rows = []
    for path in args.csvs:
        df = pd.read_csv(path)
        name = pathlib.Path(path).stem
        for t in args.targets:
            qps, knobs = best_qps(df, t, step=args.step)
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
