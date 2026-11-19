# Modifications log

Everything that had to change versus the upstream instructions to make TRIM run here.
This feeds report item 3 ("notes on what you need to modify to make it work").

| # | Area | Upstream | What we changed | Why | Impact on results |
|---|---|---|---|---|---|
| 1 | Platform | Linux server | Run inside WSL2 Ubuntu 22.04 on Windows 11 | Only Windows laptop available | WSL2 overhead small for CPU-bound search; absolute QPS not comparable to paper |
| 2 | Build | `cmake .. && make` then Python bindings | Skip the CMake build; build only the Python bindings (`trimlib`) | `CMakeLists.txt` hardcodes `-mavx512f …` flags; it only builds C++ examples, which the Python benchmarks don't use | None — benchmarks use `trimlib` |
| 3 | Source patch | FastScan (`tIVFPQfs`, `IVFPQFastScanSearcher`) always compiled | `env/patches/apply_patches.py` wraps FastScan in `#ifdef __AVX512F__` | FastScan uses AVX-512 intrinsics unconditionally (e.g. `hnswlib::L2SqrSIMD16ExtAVX512`, `__m512`), so `trimlib` fails to compile on AVX2-only CPUs (i9-13900H) | FastScan variants (`IVFPQfs`, `tIVFPQfs`) unavailable; they are out of scope. tHNSW / tIVFPQ unaffected |
| 4 | SIMD | Paper machine has AVX-512 | Bindings compiled with `-march=native` → AVX2 distance kernels | Hardware | Both TRIM and baselines use the same AVX2 kernels, so relative speedups stay comparable; absolute QPS lower |
| 5 | Dependencies | `apt install libopenblas-dev liblapack-dev libhdf5-dev`, unpinned pip | No system libs; pinned pip versions in `env/requirements.txt` | Those libs were only needed by the CMake build; pinning makes the package reproducible; avoids needing sudo | None |
| 6 | Install | `python setup.py install` | `pip install --no-build-isolation .` after `build_ext --inplace` | `setup.py install` is deprecated; isolated build can't see numpy/pybind11 | None |
| 7 | Memory | 512 GB RAM | WSL2 sees 7.6 GB RAM + 2 GB swap | Laptop | GIST peak estimate ~8–12 GB (`bench.py` keeps the 3.84 GB base array while hnswlib holds its own 3.84 GB copy, plus the TRIM searcher's index). Plan: raise WSL memory to 12 GB via `.wslconfig`; fallback is subsampling GIST |
| 9 | HNSW baseline | `bench/hnsw.py` (plain hnswlib) | Replaced with `env/patches/hnsw.py`, which loads the same saved graph as tHNSW and implements the `bench.py` interface | Upstream `hnsw.py` lacks `ann_query`, `set_data` and the counters, so `-m hnsw` crashes. The workaround `-m trim` with `dco:"exact"` is unfair: ExactDCO's "lower bound" is the exact distance, so most distances are computed twice and its pruning counters are meaningless | Baseline is real HNSWLIB, as in the paper; QPS is comparable |
| 10 | Bench CSV | `bench.py` always writes a `gamma` column | Pass `gamma:[0.0]` to baselines (ignored) | Otherwise `KeyError: ['gamma'] not in index` after the search finishes | None |
| 8 | Data | Download by hand from Hugging Face | `scripts/download_data.sh` pins dataset revision `e7dc2bd` and checks each file's SHA-256 (from HF LFS metadata) and array shapes | Reproducibility | None. Shapes match paper Table 1: NYTimes 290K×256 / 10K queries, GloVe 1,183,514×100 / 10K, GIST 1M×960 / 1K |
