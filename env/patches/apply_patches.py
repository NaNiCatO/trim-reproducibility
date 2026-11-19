"""Patch the upstream TRIM checkout (see docs/modifications.md).

1. AVX-512 guard. The FastScan variant (tIVFPQfs / IVFPQFastScanSearcher) uses
   AVX-512 intrinsics unconditionally, so the extension fails to compile on
   AVX2-only CPUs. FastScan is out of scope; compile it only with __AVX512F__.
2. Memory leaks in tIVFPQ (no change to search logic or results):
   - tIVFPQ::compute_recons_errors() allocates `new float[d]` per data vector and
     never frees it: leaks n*d*4 bytes (3.84 GB on GIST), causing OOM in WSL.
   - IVFPQ searcher allocates two M*ksub tables per query with `new[]` and only
     one of three search paths frees them (the default tIVFPQ path does not).

Idempotent: running it twice is a no-op.
Usage: python apply_patches.py <path-to-TRIM-checkout>
"""
import pathlib
import sys

MARKER = "/* trim-repro: avx512 guard */"


LEAK_MARKER = "/* trim-repro: leak fix */"


def patch(path: pathlib.Path, edits, marker=MARKER):
    """edits: (old, new) or (old, new, expected_count) tuples."""
    text = path.read_text()
    if marker in text:
        print(f"already patched: {path} ({marker})")
        return
    for edit in edits:
        old, new = edit[0], edit[1]
        count = edit[2] if len(edit) > 2 else 1
        if text.count(old) != count:
            sys.exit(f"patch anchor found {text.count(old)}x (expected {count}) in {path}:\n{old}")
        text = text.replace(old, new)
    path.write_text(marker + "\n" + text)
    print(f"patched: {path} ({marker})")


def main(root: str):
    fwd = pathlib.Path(root) / "include/trim/trim-forwards.h"
    patch(fwd, [
        (
            '#include "trim/detail/searcher/ivfpqfs_searcher.h"\n',
            '#ifdef __AVX512F__\n#include "trim/detail/searcher/ivfpqfs_searcher.h"\n#endif\n',
        ),
        (
            "std::unique_ptr<ISearcher> create_ivfpqfs_searcher(const Dict& options) {\n",
            "#ifdef __AVX512F__\nstd::unique_ptr<ISearcher> create_ivfpqfs_searcher(const Dict& options) {\n",
        ),
        (
            "  return searcher;\n}\n\n}  // namespace detail\n",
            "  return searcher;\n}\n#endif  // __AVX512F__\n\n}  // namespace detail\n",
        ),
        (
            "    } else if (index_type == T_IVFPQFS) {\n      return detail::create_ivfpqfs_searcher(options);\n    }\n",
            "    }\n#ifdef __AVX512F__\n    else if (index_type == T_IVFPQFS) {\n      return detail::create_ivfpqfs_searcher(options);\n    }\n#endif\n",
        ),
    ])

    root_p = pathlib.Path(root) / "include/trim/detail"
    patch(root_p / "index/tIVFPQ.h", [
        (
            "                float* x_approx = new float[this->d];\n",
            "                std::vector<float> x_approx_buf(this->d);\n"
            "                float* x_approx = x_approx_buf.data();\n",
        ),
    ], marker=LEAK_MARKER)
    patch(root_p / "searcher/ivfpq_searcher.h", [
        (
            "            float* sim_table = new float[M * ksub];\n"
            "            float* sim_table_2 = new float[M * ksub];\n",
            "            std::unique_ptr<float[]> sim_table_buf(new float[M * ksub]);\n"
            "            std::unique_ptr<float[]> sim_table_2_buf(new float[M * ksub]);\n"
            "            float* sim_table = sim_table_buf.get();\n"
            "            float* sim_table_2 = sim_table_2_buf.get();\n",
            3,
        ),
        (
            "            delete[] sim_table;\n            delete[] sim_table_2;\n",
            "",
        ),
    ], marker=LEAK_MARKER)

    # 3. bench.py memory: with TRIM_FREE_BASE=1, drop Python's copy of the base
    #    vectors before loading the index. HNSW searchers (hnswlib, tHNSW) keep
    #    their own copy inside the index and HNSWSearcher::set_data is a no-op,
    #    so the Python copy only doubles peak memory (8+ GB on GIST). Do NOT set
    #    it for tIVFPQ, which keeps a pointer to the Python array.
    bench = pathlib.Path(root) / "bench/bench.py"
    patch(bench, [
        (
            '    print(f"Loading index from {save_index_path}...")\n',
            '    if os.environ.get("TRIM_FREE_BASE") == "1":\n'
            '        dataset.base = None\n'
            '        import gc; gc.collect()\n'
            '    print(f"Loading index from {save_index_path}...")\n',
        ),
        (
            "    alg.set_data(dataset.base)\n",
            "    if dataset.base is not None:\n        alg.set_data(dataset.base)\n",
        ),
    ], marker="# trim-repro: free base")


if __name__ == "__main__":
    main(sys.argv[1])
