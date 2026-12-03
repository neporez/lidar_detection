#!/usr/bin/env bash
# double-click helper used by 설치하기.desktop / 실행하기.desktop (opened in a terminal by the desktop entry)
#   bash launcher.sh install     -> install_binary.sh
#   bash launcher.sh run         -> source env.sh; perception_viz.launch.py input:=packets
cd "$(dirname "$(readlink -f "$0")")"
case "${1:-}" in
  install)
    bash install_binary.sh; echo; read -r -p "설치가 끝났습니다. Enter 를 누르면 창이 닫힙니다." _ ;;
  run)
    if [ ! -f env.sh ]; then echo "먼저 '설치하기' 를 실행하세요 (env.sh 가 없습니다)."; read -r -p "" _; exit 1; fi
    set +u; source env.sh
    ros2 launch lidar_perception_bringup perception_viz.launch.py input:=packets
    read -r -p "Enter 를 누르면 창이 닫힙니다." _ ;;
  *) echo "usage: launcher.sh install|run"; read -r -p "" _ ;;
esac
