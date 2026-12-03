# 컴파일 배포판 설치 및 실행

소스코드 없이 실행하는 배포판 `lidar_detection_binary.tar.gz` 입니다. 압축을 풀면 아래 세 항목이 보입니다.

| 항목 | 내용 |
|---|---|
| `install/` | ROS 2 패키지의 빌드 결과. 탐지·추적·시각화 노드(컴파일된 모듈), 메시지 패키지, launch 파일, 파라미터 yaml, RViz 설정, 모델 설정과 체크포인트 2종 |
| `설치하기.sh` | 설치 실행 파일 (파일 관리자에서 오른쪽 클릭 → "프로그램으로 실행") |
| `실행 방법.txt` | 설치·실행·파라미터 변경 안내 (이 문서와 같은 내용) |

받는 PC에 필요한 것: Ubuntu 26.04, ROS 2 Lyrical, NVIDIA 드라이버 580 이상, 인터넷 연결 (PyTorch 등 내려받기), sudo 권한 (CUDA 설치 1회).

## 1. 설치

파일 관리자에서 `설치하기.sh`를 오른쪽 클릭하여 "프로그램으로 실행(Run as a Program)"을 누릅니다 (더블클릭은 Ubuntu 파일 관리자의 정책상
텍스트 편집기로 열립니다). 터미널 창이 열리고 sudo 비밀번호를 한 번 물은 뒤
CUDA 13.1, 파이썬 가상 환경(`~/venv/lidar_detection`), PyTorch와 추론에 필요한 패키지를 설치하며, 끝나면 폴더 안에 `env.sh`가
생깁니다 (30~90분). 중간에 끊기면 다시 실행하면 이어서 진행됩니다. 터미널에서 직접 설치하려면:

```bash
tar xzf lidar_detection_binary.tar.gz
cd lidar_detection_binary
bash 설치하기.sh            # = bash .lidar_detection/install_binary.sh
```

venv 위치를 바꾸려면 `VENV=/경로 bash .lidar_detection/install_binary.sh`, CUDA가 이미 설치된 PC에서는 `SKIP_APT=1`.

### 1-1. 기존 ROS 2 워크스페이스가 있는 PC에 설치할 때

```bash
EXISTING_WS=~/ros2_ws bash .lidar_detection/install_binary.sh
```

그 워크스페이스에 이미 있는 메시지 패키지(detect_msgs, gnss_msgs, ouster_sensor_msgs 등)는 배포판의 복사본 대신 기존 것을
쓰도록 정리되고(복사본은 `install/_not_used/`로 이동, 정의가 다르면 경고), `env.sh`가 기존 워크스페이스를 먼저 source 한 뒤
배포판을 source 하도록 만들어집니다. 기존 워크스페이스는 수정하지 않습니다.

## 2. 실행

매 터미널에서 `source <배포판 폴더>/env.sh` 를 먼저 실행합니다.

```bash
ros2 launch lidar_perception_bringup perception_viz.launch.py input:=packets     # 탐지 + 추적 + RViz, Ouster 원시 패킷 입력
ros2 launch lidar_perception_bringup perception.launch.py                        # 탐지 + 추적, PointCloud2 입력
ros2 launch lidar_perception_bringup detection_only.launch.py input:=packets     # 탐지만
ros2 launch lidar_perception_bringup detection_viz.launch.py                     # 탐지 + RViz
```

| launch 인자 | 기본값 | 의미 |
|---|---|---|
| `input` | `pointcloud` | `pointcloud` (드라이버의 PointCloud2) 또는 `packets` (Ouster 원시 패킷) |
| `pointcloud_qos` | `auto` | 점군 구독 QoS: `auto` (packets면 reliable, 아니면 best_effort), `reliable`, `best_effort` |
| `ouster_metadata_path` | 내장 파일 | 센서 메타데이터 JSON 경로 (packets 입력일 때) |
| `output_rate_hz` | `0.0` | 연동 출력(`/alg1/dl_pst_detection`) 발행 주기 상한 [Hz], 0 = 매 프레임. 예: `output_rate_hz:=2.0` |
| `use_sim_time` | `false` | bag 재생 시각을 쓸 때 `true` |

bag으로 시험할 때는 다른 터미널에서 `source env.sh` 후 `ros2 bag play <bag> --loop`. 동작 확인은 `ros2 topic hz /detection/objects`
(10 Hz이면 정상). 종료는 bag 재생 터미널에서 Ctrl-C, 그 다음 launch 터미널에서 Ctrl-C.

## 3. 파라미터 수정

설정 파일을 고친 뒤 노드를 다시 실행하면 적용됩니다. 경로는 배포판 폴더 기준입니다.

| 파일 | 내용 |
|---|---|
| `install/lidar_perception_bringup/share/lidar_perception_bringup/config/detection.yaml` | 탐지 노드: 입력·출력 토픽, 점수 임계값 `score_threshold`, 모델 설정 `model_config_path`, 체크포인트 `ckpt_path`, 점군 QoS |
| `.../config/tracker.yaml` | 추적 노드: 자선 포즈 토픽, 방위 규약, 연동 출력 주기 `output_rate_hz` |
| `.../config/ouster_packets.yaml` | 패킷 변환 노드: 패킷 토픽, 메타데이터 경로, 시각 기준 |
| `.../config/viz.yaml` | 시각화 노드 |
| `install/lidar_perception_detection/lib/python3.14/site-packages/lidar_perception_detection/cfgs/kriso_models/kriso_voxelnext_deploy.yaml` | 모델 추론 설정: 복셀 크기, 입력 범위, NMS·점수 임계값 |
| `.../cfgs/ckpt/` | 모델 체크포인트 2종: `voxelnext_kriso_real_epoch_80.pth` (실측 전용), `voxelnext_kriso_real_sim2000_epoch_80.pth` (실측 + 합성). `detection.yaml`의 `ckpt_path`로 선택 |
| `install/lidar_perception_tracking/lib/python3.14/site-packages/lidar_perception_tracking/tracker/config/multi_object_tracker.yaml` | 추적기 내부 파라미터 (칼만 필터, 연관 게이트) |

실행 중에는 `ros2 param set /lidar_detection_node score_threshold 0.4` 처럼 ROS 2 파라미터로도 바꿀 수 있습니다. 각 노드의
파라미터 목록은 이 문서의 노드 설명(Classes)에 있습니다.
