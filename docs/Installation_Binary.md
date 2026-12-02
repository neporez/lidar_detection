# 컴파일 배포판 설치 및 실행

소스코드 없이 실행하는 배포판 `lidar_detection_binary.tar.gz` 입니다. 탐지·추적·시각화 노드는 컴파일된 모듈(`.so`)로 들어 있고,
launch 파일과 파라미터 yaml, 학습 모델 2종은 소스판과 같습니다.

받는 PC에 필요한 것: Ubuntu 26.04, ROS 2 Lyrical, NVIDIA 드라이버 580 이상, 인터넷 연결 (PyTorch 등 내려받기), sudo 권한 (CUDA 설치 1회).

## 1. 설치

```bash
tar xzf lidar_detection_binary.tar.gz
cd lidar_detection_binary
bash install_binary.sh        # 30~60분. sudo 비밀번호를 한 번 묻고(CUDA), 나머지는 사용자 권한으로 진행
```

설치 스크립트는 CUDA 13.1을 apt로 설치하고, `~/venv/lidar_detection`에 파이썬 가상 환경을 만들어 PyTorch와 추론에 필요한
패키지를 설치한 뒤, 폴더 안에 `env.sh`를 만듭니다. 중간에 끊겨도 다시 실행하면 이어서 진행합니다. venv 위치를 바꾸려면
`VENV=/경로 bash install_binary.sh`, CUDA가 이미 설치된 PC에서는 `SKIP_APT=1 bash install_binary.sh`.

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
(10 Hz이면 정상).

## 2-1. 기존 ROS 2 워크스페이스가 있는 PC에 설치할 때

설치할 때 기존 워크스페이스를 알려 주면 됩니다.

```bash
EXISTING_WS=~/ros2_ws bash install_binary.sh
```

스크립트가 (1) 그 워크스페이스에 이미 있는 메시지 패키지(detect_msgs, gnss_msgs, ouster_sensor_msgs 등)는 배포판의 복사본을
`install/_not_used/`로 치워 기존 것을 쓰게 하고 — 메시지 정의가 다르면 경고를 출력 — (2) `env.sh`가 기존 워크스페이스를 먼저
source 한 뒤 배포판을 source 하도록 만듭니다. 이후 실행 방법은 같습니다. 기존 워크스페이스는 수정하지 않습니다.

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
