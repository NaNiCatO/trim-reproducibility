# Environment

Recorded 2026-11-14. All experiments run inside WSL2 on the machine below.

## Hardware
| Item | Value |
|---|---|
| CPU | Intel Core i9-13900H (14 cores / 20 threads), AVX2 + FMA, **no AVX-512** |
| Host RAM | 15.7 GB |
| WSL2 RAM visible | 7.6 GB (WSL default: 50% of host) |
| Disk (WSL ext4) | ~945 GB free |

Paper's in-memory machine, for comparison: Intel Xeon Gold 6342 @ 2.80 GHz, 512 GB RAM (has AVX-512).

## Software
| Item | Version |
|---|---|
| Host OS | Windows 11 Home 10.0.26200 |
| WSL kernel | 6.6.87.2-microsoft-standard-WSL2 |
| Distro | Ubuntu 22.04.5 LTS |
| Compiler | g++ 11.4.0 (`-O3 -march=native`) |
| Python | 3.10.12 (venv at `~/trim-work/venv`) |
| TRIM | `petrizhang/TRIM` @ `481811b7d0315b45d24fcfdeb05543f454f3b6da` + `env/patches/apply_patches.py` |

Python packages are pinned in [requirements.txt](requirements.txt):
numpy 1.26.4, pandas 2.2.3, scipy 1.13.1, h5py 3.11.0, faiss-cpu 1.8.0, hnswlib 0.8.0, pybind11 2.13.6, matplotlib 3.9.2, huggingface_hub 0.26.2.

## Setup
```bash
bash env/setup.sh          # creates ~/trim-work/{venv,TRIM}, builds trimlib
source ~/trim-work/venv/bin/activate
```
Prerequisites (already present on stock Ubuntu 22.04 WSL here): `build-essential git python3-venv python3-dev`.
No sudo, CMake, OpenBLAS or HDF5 system packages are needed (see [docs/modifications.md](../docs/modifications.md)).

## Known constraint
WSL2 sees only 7.6 GB, which is tight for GIST (3.6 GB raw + HNSW graph + PQ codes).
If GIST runs out of memory, raise the WSL limit in `%UserProfile%\.wslconfig` (`[wsl2]` → `memory=12GB`) and run `wsl --shutdown`.
