#!/usr/bin/env bash
# =====================================================================================================================
# build_binary.sh -- build the COMPILED distribution of lidar_detection (no Python sources in the result)
#
#   source <repo>/env.sh            # the venv with torch / spconv / pcdet (editable) of a working source install
#   pip install cython              # once
#   bash <repo>/tools/binary/build_binary.sh [out dir]      # default: <repo>/dist
#
# Result: <out>/lidar_detection_binary_<version>_<py>_<date>/ and the same as .tar.gz, containing
#   install/        colcon install space of the 8 ROS 2 packages: message packages (C++/generated code), the three
#                   Python packages as Cython-compiled .so modules (+ __init__.py, yaml, checkpoints), bringup with
#                   XML launch files only, RViz configs, parameter yaml files
#   wheels/         pcdet-<ver>-cp3XX-linux_x86_64.whl (OpenPCDet fork, compiled; CUDA ops included)
#   install_binary.sh, README_BINARY.md (from docs/Installation_Binary.md), VERSION
# Everything is built for the running interpreter (same Python minor version and GPU architecture are required on the
# target machine; Ubuntu 26.04 / Python 3.14 / sm 8.9 for the KRISO deployment PC).
# =====================================================================================================================
set -euo pipefail
trap 'printf "\n\033[1;31m[error] build_binary.sh stopped at line %s: %s\033[0m\n" "$LINENO" "$BASH_COMMAND" >&2' ERR
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-$REPO/dist}"
log() { printf '\n\033[1;34m[binary] %s\033[0m\n' "$*"; }

python -c "import Cython" 2>/dev/null || { echo "pip install cython first"; exit 1; }
python -c "import pcdet, torch, spconv" 2>/dev/null || { echo "source env.sh of a working source install first (torch / spconv / pcdet)"; exit 1; }
command -v colcon >/dev/null || { echo "colcon not found (source env.sh)"; exit 1; }
PYTAG="cp$(python -c 'import sys; print("%d%d" % sys.version_info[:2])')"
VER="$(git -C "$REPO" describe --tags --always 2>/dev/null || echo dev)"
NAME="lidar_detection_binary_${VER}_${PYTAG}_$(date +%Y%m%d)"
DIST="$OUT/$NAME"; rm -rf "$DIST"; mkdir -p "$DIST/wheels"
WS="$(mktemp -d /tmp/ld_binary_ws.XXXX)"; mkdir -p "$WS/src"; ln -s "$REPO" "$WS/src/lidar_detection"

log "1/4 colcon build (compiled modules, XML launch only) -> $DIST/install"
(cd "$WS" && LIDAR_DETECTION_BINARY=1 colcon build --install-base "$DIST/install" --build-base "$WS/build" \
    --packages-up-to lidar_perception_bringup lidar_perception_detection lidar_perception_tracking lidar_perception_viz \
    --cmake-args -DLIDAR_DETECTION_BINARY=ON --event-handlers console_cohesion+ 2>&1 | tail -15)
# no Python sources of our packages may remain in the install space (only __init__.py and the compiled modules)
# (lidar_perception_interfaces/msg/_*.py are rosidl-GENERATED message classes, not sources: they stay)
left="$(find "$DIST/install" \( -path '*/site-packages/lidar_perception_detection/*' -o -path '*/site-packages/lidar_perception_tracking/*' -o -path '*/site-packages/lidar_perception_viz/*' \) -name '*.py' ! -name '__init__.py' | wc -l)"
[ "$left" = 0 ] || { find "$DIST/install" \( -path '*/site-packages/lidar_perception_detection/*' -o -path '*/site-packages/lidar_perception_tracking/*' -o -path '*/site-packages/lidar_perception_viz/*' \) -name '*.py' ! -name '__init__.py'; echo "[error] $left source files left in install/"; exit 1; }
find "$DIST/install" -name 'cython_build' -prune -exec rm -rf {} + 2>/dev/null || true
rm -rf "$REPO"/lidar_perception_*/cython_build "$REPO"/lidar_perception_*/build "$REPO"/lidar_perception_*/*.egg-info
find "$REPO/lidar_perception_tracking" "$REPO/third_party/tracker_task" \( -name '*.cpython-*.so' -o -name '*.c' \) -delete
ls "$DIST/install"

log "2/4 pcdet wheel (compiled)"
python "$REPO/tools/binary/build_wheel.py" "$REPO/third_party/OpenPCDet" pcdet "$DIST/wheels"

log "3/4 docs, installer, version"
cp "$REPO/tools/binary/install_binary.sh" "$DIST/"
cp "$REPO/docs/Installation_Binary.md" "$DIST/README_BINARY.md"
cp "$REPO/docs/installation.sh" "$DIST/wheels/.env_installer.sh"   # install_binary.sh reuses its environment stages
printf 'lidar_detection %s\npython %s\nbuilt %s on %s\n' "$VER" "$PYTAG" "$(date -Is)" "$(hostname)" > "$DIST/VERSION"

log "4/4 archive"
(cd "$OUT" && tar czf "$NAME.tar.gz" "$NAME")
rm -rf "$WS"
du -sh "$DIST" "$OUT/$NAME.tar.gz"
log "done: $OUT/$NAME.tar.gz"
