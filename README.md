# Reproducing TRIM (CMKL 41-634, Individual Short Project, Track 1)

This repo reproduces the in-memory results of *TRIM: Accelerating High-Dimensional Vector Similarity Search with Enhanced Triangle-Inequality-Based Pruning* (Song et al., PACMMOD 2025 / SIGMOD 2026). It uses the authors' code ([petrizhang/TRIM](https://github.com/petrizhang/TRIM)), pinned and patched.

- **Report:** [report/report.pdf](report/report.pdf)
- **Headline table:** [results/comparison_table.md](results/comparison_table.md)
- **Changes from upstream:** [docs/modifications.md](docs/modifications.md)

## Requirements
- Linux, or WSL2 Ubuntu 22.04 (tested). An x86-64 CPU with AVX2 is enough; AVX-512 is not needed.
- `build-essential git python3-venv python3-dev`. No sudo needed beyond that.
- About 16 GB disk for data and indexes. 8 GB RAM is enough (peak 7.4 GB, on GIST).

## Reproduce
```bash
bash env/setup.sh            # venv at ~/trim-work, pinned deps, TRIM @ 481811b + patches
bash scripts/run_all.sh      # data -> Exp 1-5 -> 3 repeat trials -> figures + table (~6-8 h)
```
- `bash scripts/run_all.sh quick` runs a NYTimes-only check in about 30 minutes. It overwrites `results/hnsw/nytimes_*`.
- **Verified from a clean clone** (2026-11-20): a fresh clone with a fresh `TRIM_WORK` ran `setup.sh`, then `run_all.sh quick`, then `make_plots.py` with no manual steps. tHNSW/HNSW on NYTimes came out at 3.8× at 0.95 recall@10 and 2.4× at 0.98, against 4.07× ± 0.94 and 2.16× ± 0.10 in `results/repeats`.
- `python plots/make_plots.py` regenerates the figures and the table from the CSVs already in `results/`, in about 20 seconds.
- Set `TRIM_WORK` to keep data and indexes somewhere other than `~/trim-work`.
- Keep the machine idle while timing runs. All queries are single-threaded.

## Layout
| Path | What |
|---|---|
| `env/` | `setup.sh`, pinned `requirements.txt`, `patches/` (AVX-512 guard, tIVFPQ leak fixes, hnswlib baseline wrapper, memory option), `ENVIRONMENT.md` |
| `scripts/` | data download, index builds, γ derivation, experiment sweeps, Pareto/aggregation |
| `results/` | CSVs and one README per experiment. `repeats/` holds the 3-trial numbers cited in the report. `diag_ivfpq/` and `ivf_checks/` are superseded diagnostics, kept for the record |
| `plots/` | `make_plots.py` and the figures |
| `report/` | `report.docx` (Word source) and `report.pdf` (exported from Word) |
