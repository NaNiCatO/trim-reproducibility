"""Aggregate repeated trials (results/repeats/trial*/) into mean ± std (CMKL-87).

For each trial, QPS at each recall target is computed with scripts/pareto.py
(log-QPS interpolated along the Pareto frontier); the speedup is the per-trial
ratio TRIM / baseline. Reports mean ± sample std over trials where both methods
reach the target. Writes results/repeats/summary.csv and prints markdown.

Usage: python scripts/aggregate_repeats.py
"""
import pathlib
import sys

import numpy as np
import pandas as pd

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from pareto import best_qps  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[1]
REP = ROOT / "results/repeats"

# (group, csv stem of baseline, csv stem of TRIM, targets)
GRAPH = [(f"{ds} k={k}", f"hnsw/{ds}_k{k}_HNSW", f"hnsw/{ds}_k{k}_tHNSW", [0.95, 0.98, 0.99])
         for ds in ("nytimes", "glove", "gist") for k in (10, 100)]
IVF = [("NYTimes m=16", "ivf/nytimes_m16_IVFPQ", "ivf/nytimes_m16_tIVFPQ", [0.8]),
       ("NYTimes m=16 (hi nprobe)", "ivf/nytimes_m16_hi_IVFPQ", "ivf/nytimes_m16_hi_tIVFPQ", [0.9, 0.93, 0.95]),
       ("GloVe m=10", "ivf/glove_m10_IVFPQ", "ivf/glove_m10_tIVFPQ", [0.9, 0.95, 0.97]),
       ("GloVe m=25", "ivf/glove_m25_IVFPQ", "ivf/glove_m25_tIVFPQ", [0.9, 0.95, 0.97, 0.99]),
       ("GIST m=30", "ivf/gist_m30_IVFPQ", "ivf/gist_m30_tIVFPQ", [0.9, 0.95, 0.97, 0.99])]


def fmt(vals):
    vals = [v for v in vals if v is not None and not np.isnan(v)]
    if not vals:
        return "—", np.nan, np.nan
    m = float(np.mean(vals))
    s = float(np.std(vals, ddof=1)) if len(vals) > 1 else 0.0
    return f"{m:,.0f} ± {s:,.0f}", m, s


def main():
    trials = sorted(REP.glob("trial*"))
    if not trials:
        sys.exit("no trials in results/repeats")
    rows = []
    for family, specs in (("graph", GRAPH), ("ivf", IVF)):
        for group, bstem, tstem, targets in specs:
            for t in targets:
                bq, tq, sp = [], [], []
                for tr in trials:
                    bf, tf = tr / f"{bstem}.csv", tr / f"{tstem}.csv"
                    if not (bf.exists() and tf.exists()):
                        continue
                    b, _ = best_qps(pd.read_csv(bf), t)
                    q, _ = best_qps(pd.read_csv(tf), t)
                    bq.append(b if b is not None else np.nan)
                    tq.append(q if q is not None else np.nan)
                    if b and q:
                        sp.append(q / b)
                bs, bm, _ = fmt(bq)
                ts, tm, _ = fmt(tq)
                rows.append({
                    "family": family, "setting": group, "recall": t,
                    "baseline QPS": bs, "TRIM QPS": ts,
                    "speedup": (f"{np.mean(sp):.2f}× ± {np.std(sp, ddof=1):.2f}" if len(sp) > 1
                                else (f"{sp[0]:.2f}×" if sp else "—")),
                    "speedup_mean": np.mean(sp) if sp else np.nan,
                    "speedup_std": np.std(sp, ddof=1) if len(sp) > 1 else np.nan,
                    "baseline_cv": (np.nanstd(bq, ddof=1) / bm) if len(bq) > 1 and bm == bm else np.nan,
                    "trim_cv": (np.nanstd(tq, ddof=1) / tm) if len(tq) > 1 and tm == tm else np.nan,
                    "n_trials": len(sp),
                })
    df = pd.DataFrame(rows)
    df.to_csv(REP / "summary.csv", index=False)
    show = ["setting", "recall", "baseline QPS", "TRIM QPS", "speedup", "n_trials"]
    print(f"trials: {[t.name for t in trials]}\n")
    for fam, title in (("graph", "Graph: tHNSW vs hnswlib"), ("ivf", "IVF: tIVFPQ vs IVFPQ (tuned rerank)")):
        print(f"## {title}\n")
        print(df[df.family == fam][show].to_markdown(index=False))
        print()
    cv = pd.concat([df["baseline_cv"], df["trim_cv"]]).dropna()
    print(f"QPS coefficient of variation across trials: median {cv.median():.1%}, max {cv.max():.1%}")


if __name__ == "__main__":
    main()
