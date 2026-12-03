#!/usr/bin/env bash
# =====================================================================================================================
# install_binary.sh -- install the COMPILED distribution of lidar_detection on Ubuntu 26.04 / ROS 2 Lyrical
#
#   tar xzf lidar_detection_binary.tar.gz && cd lidar_detection_binary
#   bash .lidar_detection/install_binary.sh   (or double-click 설치하기.desktop)   # sudo once (CUDA apt packages); the rest is user level
#   source env.sh                          # in every terminal; then e.g.
#   ros2 launch lidar_perception_bringup perception.launch.py input:=packets
#
# No source code of the perception packages is needed or installed: the ROS 2 packages come as a prebuilt install
# space (install/) with Cython-compiled modules, OpenPCDet comes as a compiled wheel (wheels/). The Python runtime,
# PyTorch, spconv and CUDA still have to exist on this machine; this script sets them up exactly like the source
# installer (same venv, same versions). Requirements: Python 3.<same minor as the build> and the same GPU architecture.
# Environment overrides: VENV, CUDA_VER, ARCH, SRC_DIR, SKIP_APT=1  (same meaning as docs/installation.sh)
#   EXISTING_WS=<path>   an existing colcon workspace (e.g. ~/ros2_ws) to run alongside: message packages that it already provides
#                        (detect_msgs, gnss_msgs, ouster_sensor_msgs, ...) are removed from this install space (their .msg files are
#                        compared first) and env.sh sources that workspace before this one.
# =====================================================================================================================
set -euo pipefail
trap 'printf "\n\033[1;31m[error] install_binary.sh stopped at line %s: %s\033[0m\n" "$LINENO" "$BASH_COMMAND" >&2' ERR
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"      # <dist>/.lidar_detection (installer, packages, tools)
ROOT="$(cd "$HERE/.." && pwd)"                            # <dist>: install/, env.sh
VENV="${VENV:-$HOME/venv/lidar_detection}"
log() { printf '\n\033[1;34m[install-binary] %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m[error] %s\033[0m\n' "$*" >&2; exit 1; }

[ -d "$ROOT/install" ] && [ -d "$HERE/wheels" ] || die "run this script from the extracted lidar_detection_binary folder (.lidar_detection/install_binary.sh)"
PYTAG="cp$(python3 -c 'import sys; print("%d%d" % sys.version_info[:2])')"
WHEEL="$(ls "$HERE"/wheels/pcdet-*.whl | head -1)"
case "$WHEEL" in *"$PYTAG"*) ;; *) die "this distribution was compiled for another Python version ($(basename "$WHEEL")); system python3 is $PYTAG" ;; esac

# 1. environment
if ls "$HERE"/wheels/torch-*.whl >/dev/null 2>&1; then
  # OFFLINE variant: every wheel is in wheels/ (torch + nvidia CUDA runtime libraries, cumm, spconv, deps, pcdet):
  # no internet, no CUDA toolkit, no compiler. Only python3 (+ venv module), the NVIDIA driver and ROS 2 are needed.
  OFFLINE=1
  log "1/3 Python environment (venv $VENV) from the bundled wheels (offline)"
  command -v nvidia-smi >/dev/null || die "nvidia-smi not found: install the NVIDIA driver (>= 580 for CUDA 13) first"
  python3 -c 'import venv' 2>/dev/null || die "python3-venv missing (sudo apt install python3-venv)"
  [ -x "$VENV/bin/python" ] || python3 -m venv --system-site-packages "$VENV"
  source "$VENV/bin/activate"
  python -m pip install -q --no-index --find-links "$HERE/wheels" wheel "setuptools<80"
  pip install -q --no-index --find-links "$HERE/wheels" torch torchvision
  # cumm / spconv were built against the full CUDA toolkit (e.g. 13.1) and link libnvrtc-builtins.so.<that version>; the nvrtc wheel
  # torch pulls in may be older (13.0) -> install the matching nvrtc wheel on top (newest nvidia_cuda_nvrtc wheel in wheels/)
  NVRTC="$(ls "$HERE"/wheels/nvidia_cuda_nvrtc-*.whl 2>/dev/null | sort -V | tail -1)"
  [ -n "$NVRTC" ] && pip install -q --no-deps "$NVRTC"
  pip install -q --no-index --find-links "$HERE/wheels" numpy llvmlite numba tensorboardX easydict scikit-image tqdm SharedArray opencv-python pyquaternion pyyaml ouster-sdk pccm pybind11 ninja
  pip install -q --no-index --find-links "$HERE/wheels" "$HERE"/wheels/cumm*.whl "$HERE"/wheels/spconv*.whl   # cumm-cuXXX / spconv-cuXXX (prebuilt CUDA cores)
  python -c "import torch, spconv.pytorch; print('torch', torch.__version__, 'cuda', torch.cuda.is_available())"
  # the CUDA runtime comes from the nvidia-* wheels; the loader finds them once torch is imported, env.sh adds them to LD_LIBRARY_PATH too
  NVLIB="$(python -c 'import os, nvidia; print(":".join(sorted(os.path.join(p, d, "lib") for p in nvidia.__path__ for d in os.listdir(p) if os.path.isdir(os.path.join(p, d, "lib")))))')"
  printf 'export CUDA_HOME=\nexport TORCH_CUDA_ARCH_LIST=""\nexport NVIDIA_PIP_LIBS=%s\n' "$NVLIB" > "$VENV/perception_env.sh"
else
  OFFLINE=0
  # ONLINE variant: CUDA apt packages, venv, PyTorch, python deps, cumm + spconv -- stages 1-4 of the source installer,
  # run with the repository checks / OpenPCDet / checkpoint / colcon stages disabled
  log "1/3 Python environment (venv $VENV): CUDA, PyTorch, spconv"
  BINARY_ENV_ONLY=1 VENV="$VENV" WS="$HERE" bash "$HERE/wheels/.env_installer.sh"
fi

# 2. OpenPCDet (compiled wheel) into the venv. CUDA must be on PATH / LD_LIBRARY_PATH here: spconv's prebuilt core library
#    needs the CUDA runtime libraries, and if that import fails spconv falls back to a (long, nvcc-dependent) JIT rebuild.
log "2/3 OpenPCDet (compiled)"
source "$VENV/bin/activate"
source "$VENV/perception_env.sh"      # CUDA_HOME + arch (online) / nvidia pip library dirs (offline), written by the environment stage
if [ "$OFFLINE" = 1 ]; then export LD_LIBRARY_PATH="$NVIDIA_PIP_LIBS:${LD_LIBRARY_PATH:-}"; else export PATH="$CUDA_HOME/bin:$PATH" LD_LIBRARY_PATH="$CUDA_HOME/lib64:${LD_LIBRARY_PATH:-}"; fi
pip uninstall -y -q pcdet 2>/dev/null || true
pip install --no-cache-dir -q "$WHEEL"
python -c "import pcdet, pcdet.models; print('pcdet', pcdet.__version__)"

# 3. the prebuilt install space: point the console scripts at this venv's interpreter and write env.sh
log "3/3 ROS 2 install space"
ROS_DISTRO="${ROS_DISTRO:-lyrical}"
EXISTING_WS="${EXISTING_WS:-}"
if [ -n "$EXISTING_WS" ]; then
  [ -f "$EXISTING_WS/install/setup.bash" ] || die "EXISTING_WS=$EXISTING_WS has no install/setup.bash (build it first)"
  set +u; source "/opt/ros/$ROS_DISTRO/setup.bash"; source "$EXISTING_WS/install/setup.bash"; set -u
  mkdir -p "$ROOT/install/_not_used"
  for d in "$ROOT"/install/*/; do
    pkg="$(basename "$d")"; case "$pkg" in lidar_perception_*|_not_used) continue ;; esac
    other="$(ros2 pkg prefix "$pkg" 2>/dev/null || true)"
    [ -n "$other" ] || continue
    # compare the message definitions: a different definition on the existing side is a real conflict
    ours="$(cat "$d"/share/"$pkg"/msg/*.idl 2>/dev/null | sha256sum | cut -c1-12)"; theirs="$(cat "$other"/share/"$pkg"/msg/*.idl 2>/dev/null | sha256sum | cut -c1-12)"   # rosidl installs the definitions as .idl
    if [ "$ours" = "$theirs" ]; then echo "[note] $pkg already provided by $other (same message definitions) -> using the existing one"
    else echo "[WARN] $pkg already provided by $other but its message definitions DIFFER from ours -> using the existing one; check that the fields our nodes publish still exist"; fi
    rm -rf "$ROOT/install/_not_used/$pkg"; mv "$d" "$ROOT/install/_not_used/"
  done
fi
for f in "$ROOT"/install/lidar_perception_*/lib/lidar_perception_*/*; do
  [ -f "$f" ] && head -c2 "$f" | grep -q '#!' && sed -i "1s|^#!.*python.*|#!$VENV/bin/python3|" "$f" || true
done
cat > "$ROOT/env.sh" <<EOT
# source this file in every shell that runs lidar_detection (compiled distribution, generated by install_binary.sh)
source /opt/ros/$ROS_DISTRO/setup.bash
$([ -n "$EXISTING_WS" ] && echo "source $EXISTING_WS/install/setup.bash   # existing workspace (its message packages are used instead of ours)")
source $VENV/bin/activate
source $ROOT/install/setup.bash
source $VENV/perception_env.sh      # online: CUDA_HOME + arch list (keep it constant: spconv rebuilds its JIT library when it changes); offline: nvidia pip library dirs
[ -n "\$CUDA_HOME" ] && export PATH=\$CUDA_HOME/bin:\$PATH LD_LIBRARY_PATH=\$CUDA_HOME/lib64:\${LD_LIBRARY_PATH:-}
[ -n "\${NVIDIA_PIP_LIBS:-}" ] && export LD_LIBRARY_PATH=\$NVIDIA_PIP_LIBS:\${LD_LIBRARY_PATH:-}
# Fast DDS: large point clouds need the shared-memory profile on every publishing process (see docs)
export FASTDDS_DEFAULT_PROFILES_FILE=$ROOT/install/lidar_perception_bringup/share/lidar_perception_bringup/config/fastdds_large_messages.xml
export FASTRTPS_DEFAULT_PROFILES_FILE=\$FASTDDS_DEFAULT_PROFILES_FILE
EOT
set +u   # ROS 2 setup files reference unset variables
source "$ROOT/env.sh"
ros2 pkg executables lidar_perception_detection | head -3
set -u
# the wheels are copied into the venv by pip; they are not needed any more (KEEP_WHEELS=1 keeps them, e.g. to install a second venv)
if [ "${KEEP_WHEELS:-0}" != 1 ]; then rm -rf "$HERE/wheels"; fi   # installed into the venv; KEEP_WHEELS=1 keeps the directory
log "done. Every terminal:  source $ROOT/env.sh   then  ros2 launch lidar_perception_bringup perception.launch.py input:=packets"
