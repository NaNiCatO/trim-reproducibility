# Reproducing TRIM (CMKL 41-634, Individual Short Project, Track 1)

This repo reproduces the in-memory results of *TRIM: Accelerating High-Dimensional Vector Similarity Search with Enhanced Triangle-Inequality-Based Pruning* (Song et al., PACMMOD 2025 / SIGMOD 2026). It uses the authors' code ([petrizhang/TRIM](https://github.com/petrizhang/TRIM)), pinned and patched.

- **Report:** [report/report.pdf](report/report.pdf)
- **Headline table:** [results/comparison_table.md](results/comparison_table.md)
- **Changes from upstream:** [docs/modifications.md](docs/modifications.md)
- **Claims checked:** [docs/claims.md](docs/claims.md)

## Requirements
- Linux, or WSL2 Ubuntu 22.04 (tested). An x86-64 CPU with AVX2 is enough; AVX-512 is not needed.
- `build-essential git python3-venv python3-dev`. No sudo needed beyond that.
- About 12 GB disk for data, indexes and the venv (measured). 8 GB RAM is enough (largest measured peak 7.3 GB, GIST IVFPQ).

## Reproduce
```bash
bash env/setup.sh            # venv at ~/trim-work, pinned deps, TRIM @ 481811b + patches
bash scripts/run_all.sh      # data -> Exp 1-5 -> 3 repeat trials -> figures + table (~5 h)
```
- `bash scripts/run_all.sh quick` runs a NYTimes-only check in about 15 minutes after setup (10–16 min in our clean-clone runs). It overwrites `results/hnsw/nytimes_*`.
- The ~5 h full-run figure is the sum of the stages as we ran them on the i9-13900H laptop: graph builds plus Exp 1 ≈ 1 h, IVF builds ≈ 1 h, Exp 2 ≈ 20 min, Exp 3+4 ≈ 15 min, repeats ≈ 2.2 h. The whole pipeline has not been timed in one go.
- **Verified from a clean clone:** a fresh clone with a fresh `TRIM_WORK` runs `setup.sh`, then `run_all.sh quick`, then `make_plots.py` with no manual steps. See `results/clean_check.log` for the latest run.
- `python plots/make_plots.py` regenerates the figures and the table from the CSVs already in `results/`, in about 20 seconds.
- Set `TRIM_WORK` to keep data and indexes somewhere other than `~/trim-work`.
- Keep the machine idle while timing runs. All queries are single-threaded.
- Any failed or killed benchmark run stops the pipeline. Per-run logs, including peak memory, are written to `$TRIM_WORK/logs/`.

## Layout
| Path | What |
|---|---|
| `env/` | `setup.sh`, pinned `requirements.txt`, `patches/` (AVX-512 guard, tIVFPQ leak fixes, hnswlib baseline wrapper, memory option), `ENVIRONMENT.md` |
| `scripts/` | `common.sh` (datasets, index parameters, the benchmark runner, γ derivation), data download, index builds, the experiment sweeps (their parameter grids live in each `run_*.sh`), Pareto/aggregation. `legacy/` holds superseded one-off scripts |
| `results/` | CSVs and one README per experiment. `repeats/` holds the 3-trial numbers cited in the report; `gamma/` holds the γ derived per index. `smoke/`, `diag_ivfpq/` and `ivf_checks/` are superseded diagnostics, kept for the record |
| `plots/` | `make_plots.py` and the figures |
| `report/` | `report.docx` (Word source) and `report.pdf` (exported from Word) |
