#!/usr/bin/env bash
# =====================================================================================================================
# make_offline_wheels.sh -- collect every wheel of the OFFLINE distribution (variant B) into one directory
#
#   source <repo>/env.sh                                   # venv of a working source install (torch, cumm, spconv editable)
#   bash tools/binary/make_offline_wheels.sh [wheel dir]   # default ~/offline_wheels; then
#   OFFLINE_WHEELS=~/offline_wheels bash tools/binary/build_binary.sh
#
# Downloads torch / torchvision (CUDA 13 build, brings the nvidia-* runtime wheels) and the python dependencies, and builds
# cumm + spconv wheels from clean copies of their source trees for a RANGE of GPU architectures (fat binaries), so the
# bundle runs on any GPU of that range. ARCHES below = RTX 20/30/40, A100, H100 (sm 12.0 / RTX 50 is not supported by cumm 0.7.11). Build time ~1-2 h (spconv).
# The wheels are specific to the running Python minor version (cp3XX) -- build on the same Ubuntu release as the target.
# =====================================================================================================================
set -euo pipefail
W="${1:-$HOME/offline_wheels}"; mkdir -p "$W"
ARCHES="${ARCHES:-7.5;8.0;8.6;8.9;9.0}"   # cumm 0.7.11 does not know sm 12.0 (RTX 50)
SRC_DIR="${SRC_DIR:-$HOME/.local/src}"
TORCH_SPEC="${TORCH_SPEC:-torch==2.12.0 torchvision==0.27.0}"
TORCH_INDEX="${TORCH_INDEX:-https://download.pytorch.org/whl/cu130}"
PIP_DEPS="numpy==2.4.6 llvmlite==0.48.0 numba==0.66.0 tensorboardX==2.6.5 easydict==1.13 scikit-image tqdm==4.67.3 SharedArray==3.2.4 opencv-python pyquaternion pyyaml ouster-sdk==1.0.1 pccm pybind11 ninja setuptools<80 wheel"
log() { printf '\n\033[1;34m[offline-wheels] %s\033[0m\n' "$*"; }
log "1/3 torch + dependencies -> $W (download)"
pip download --no-cache-dir -d "$W" $TORCH_SPEC --index-url "$TORCH_INDEX"
pip download --no-cache-dir -d "$W" $PIP_DEPS
# nvrtc of the toolkit version cumm/spconv are built with (torch's own nvrtc wheel is usually one minor version older)
CUDA_VER="${CUDA_VER:-$(nvcc --version | grep -o 'release [0-9.]*' | cut -d' ' -f2)}"
pip download --no-cache-dir --no-deps -d "$W" "nvidia-cuda-nvrtc==${CUDA_VER}.*"
log "2/3 cumm + spconv wheels for arches $ARCHES (clean source copies)"
# *_DISABLE_JIT=1 makes setup.py compile the CUDA core into the wheel (as the official cumm-cuXXX / spconv-cuXXX wheels are
# built); without it the wheel is pure Python and compiles at first import, which needs nvcc on the target machine.
CUDA_VER="${CUDA_VER:-$(nvcc --version | grep -o 'release [0-9.]*' | cut -d' ' -f2)}"
export CUMM_CUDA_ARCH_LIST="$ARCHES" TORCH_CUDA_ARCH_LIST="$ARCHES" CUMM_CUDA_VERSION="$CUDA_VER" CUMM_DISABLE_JIT=1 SPCONV_DISABLE_JIT=1
B="$(mktemp -d /tmp/offline_build.XXXX)"
for p in cumm spconv; do
  [ -d "$SRC_DIR/$p" ] || { echo "[error] $SRC_DIR/$p missing (run docs/installation.sh first)"; exit 1; }
  cp -r "$SRC_DIR/$p" "$B/$p"; rm -rf "$B/$p/$p/build" "$B/$p/build" "$B/$p"/*.egg-info
  sed -i 's/std="c++14"/std="c++17"/g' "$B/$p/setup.py"      # CUDA 13 libcu++ needs C++17 (same patch as docs/installation.sh applies to pccm)
  pip wheel --no-deps --no-build-isolation -w "$W" "$B/$p"
done
rm -rf "$B"
echo "$ARCHES" > "$W/ARCHES"
log "3/3 done: $(ls "$W" | wc -l) files, $(du -sh "$W" | cut -f1)"
