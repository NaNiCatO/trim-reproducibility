# Legacy scripts (superseded, kept for the record)

These produced the intermediate diagnostics in `results/smoke/`, `results/diag_ivfpq/` and `results/ivf_checks/`. They are **not** part of `scripts/run_all.sh`. Their results were taken before later fixes (tIVFPQ memory leaks, single-threading, frontier interpolation) and are superseded by `results/hnsw`, `results/ivf` and `results/repeats`.

| Script | Produced |
|---|---|
| `smoke_test.sh` | `results/smoke/`: first end-to-end NYTimes run |
| `diag_ivfpq.sh` | `results/diag_ivfpq/`: NYTimes PQ-size sweep (before the leak fix) |
| `ivf_checks.sh` | `results/ivf_checks/`: high-nprobe NYTimes + GloVe, γ derivation |
| `ivf_gist.sh` | `results/ivf_checks/gist_*`: GIST build + memory check |
