#!/usr/bin/env bash
# 설치하기.sh -- 파일 관리자에서 오른쪽 클릭 -> "프로그램으로 실행(Run as a Program)" 하거나, 터미널에서 bash 설치하기.sh
# 터미널 창을 열어 .lidar_detection/install_binary.sh 를 실행한다 (sudo 비밀번호 입력과 진행 상황을 볼 수 있도록).
cd "$(dirname "$(readlink -f "$0")")"
CMD='bash .lidar_detection/launcher.sh install'
if [ -t 0 ]; then exec bash -c "$CMD"; fi            # already in a terminal
for t in ptyxis gnome-terminal konsole xfce4-terminal x-terminal-emulator xterm; do
  command -v "$t" >/dev/null 2>&1 || continue
  case "$t" in
    ptyxis|gnome-terminal) exec "$t" -- bash -c "$CMD" ;;
    konsole)               exec konsole -e bash -c "$CMD" ;;
    *)                     exec "$t" -e bash -c "$CMD" ;;
  esac
done
zenity --error --text="터미널을 찾지 못했습니다. 터미널에서  bash .lidar_detection/install_binary.sh  를 실행하세요." 2>/dev/null || true
