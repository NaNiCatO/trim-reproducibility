"""Patch the upstream TRIM checkout so the Python bindings build on CPUs without AVX-512.

The FastScan variant (tIVFPQfs / IVFPQFastScanSearcher) uses AVX-512 intrinsics
unconditionally, so the whole extension fails to compile on AVX2-only CPUs
(e.g. Intel 13th-gen laptop chips). FastScan is outside this project's scope, so
we compile it only when __AVX512F__ is defined. tHNSW and tIVFPQ are unaffected.

Idempotent: running it twice is a no-op.
Usage: python apply_patches.py <path-to-TRIM-checkout>
"""
import pathlib
import sys

MARKER = "/* trim-repro: avx512 guard */"


def patch(path: pathlib.Path, edits):
    text = path.read_text()
    if MARKER in text:
        print(f"already patched: {path}")
        return
    for old, new in edits:
        if text.count(old) != 1:
            sys.exit(f"patch anchor not found exactly once in {path}:\n{old}")
        text = text.replace(old, new)
    path.write_text(MARKER + "\n" + text)
    print(f"patched: {path}")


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


if __name__ == "__main__":
    main(sys.argv[1])
