# 컴파일 배포판 만들기 (개발자용 메모)

(배포판 사용자용 문서는 docs/Installation_Binary.md. 아래는 빌드 원리와 절차.)


소스코드 없이 실행하는 배포 형태입니다. 저장소의 `binary-release` 브랜치에서 `tools/binary/build_binary.sh`로 만들며, 결과물
`lidar_detection_binary_<버전>_<파이썬>_<날짜>.tar.gz` 하나에 실행에 필요한 것이 모두 들어 있습니다.

## 1. 구성과 원리

| 구성 요소 | 내용 | 형태 |
|---|---|---|
| `install/` | ROS 2 패키지 8개의 빌드 결과 (colcon install space) | 메시지 패키지 4개(C++ 빌드 결과와 생성 코드), 탐지·추적·시각화 패키지 3개(Cython으로 컴파일한 `.so` 모듈), bringup(launch XML, 파라미터 yaml, RViz 설정) |
| `wheels/pcdet-*.whl` | 탐지 모델 구현(OpenPCDet 포크) | 컴파일된 파이썬 wheel. CUDA 연산 `.so` 포함 |
| `install_binary.sh` | 설치 스크립트 | 실행 환경(CUDA, venv, PyTorch, spconv) 구성 + wheel 설치 + `env.sh` 생성 |
| `README_BINARY.md` | 이 문서 | |
| `VERSION` | 빌드 버전, 파이썬 버전, 빌드 일시 | |

탐지·추적·시각화 패키지의 파이썬 모듈(`detection_node.py`, `model_adapter.py`, `tracking_node.py` 등)은 Cython으로 C 코드로
변환한 뒤 컴파일한 CPython 확장 모듈(`*.cpython-314-x86_64-linux-gnu.so`)로 들어 있습니다. 파이썬은 `import` 시 `.py` 대신
이 `.so`를 읽어 들이므로 동작은 소스 설치와 같고, 각 패키지에는 빈 `__init__.py`, `.so` 모듈, 설정 파일(yaml, json), 모델
체크포인트(`.pth`)만 남습니다. launch 파일도 파이썬이 아닌 XML(`*.launch.xml`)만 포함합니다. 즉 이 배포판에서 사람이 읽을 수
있는 파일은 설정(yaml, XML launch, RViz 설정, 메시지 정의)뿐이며, 알고리즘 코드는 들어 있지 않습니다.

컴파일하지 않고 `.py`로 남는 모듈은 numba JIT을 쓰는 OpenPCDet 모듈 3개(`centernet_utils.py`, `eval/iou_utils.py`,
`eval/evaluation.py`: numba가 파이썬 바이트코드를 필요로 함)와 Cython이 거부하는 상류 모듈 1개(`hungarian_assigner.py`, 추론에
사용되지 않음)입니다.

**전제 조건.** `.so`는 빌드한 PC와 같은 파이썬 부(minor) 버전과 GPU 아키텍처에서만 동작합니다. KRISO 배포 PC 기준:
Ubuntu 26.04, 시스템 Python 3.14, NVIDIA RTX 40 계열(compute capability 8.9), 드라이버 580 이상, ROS 2 Lyrical. 파이썬
런타임·PyTorch·spconv·CUDA는 `.so` 안에 들어 있지 않으므로 설치 스크립트가 소스 설치와 같은 방식으로 venv에 설치합니다.

## 1-1. 두 가지 변형: 온라인판(A)과 오프라인판(B)

| | A. 온라인판 `lidar_detection_binary_<...>.tar.gz` | B. 오프라인판 `lidar_detection_binary_offline_<...>.tar.gz` |
|---|---|---|
| 크기 | 약 130 MB | 약 3 GB |
| 설치 중 인터넷 | 필요 (PyTorch 내려받기) | 불필요 |
| 받는 PC에 필요한 것 | NVIDIA 드라이버, ROS 2, python3, CUDA 툴킷(스크립트가 apt로 설치, sudo) | NVIDIA 드라이버(580 이상), ROS 2, python3 + venv 모듈 |
| CUDA 툴킷·컴파일러 | 필요 (spconv를 소스에서 빌드) | 불필요 (torch의 nvidia-* wheel이 CUDA 런타임을, cumm/spconv wheel이 컴파일된 커널을, 동봉한 nvidia-cuda-nvrtc wheel이 빌드 당시 툴킷 버전의 NVRTC를 제공) |
| 설치 시간 | 30~60분 | 수 분 (wheel 복사 설치) |
| GPU 범위 | 설치 시 PC의 GPU에 맞춰 빌드 | wheel을 만들 때 정한 범위 (`wheels/ARCHES`, 기본 RTX 20/30/40, A100, H100; RTX 50은 cumm 0.7.11 미지원) |

설치 명령과 실행 명령은 두 변형이 같습니다. `install_binary.sh`가 `wheels/`에 torch wheel이 있으면 오프라인 방식으로,
없으면 온라인 방식으로 동작합니다.

## 2. 설치

```bash
tar xzf lidar_detection_binary_<...>.tar.gz
cd lidar_detection_binary_<...>
bash install_binary.sh            # sudo 1회 (CUDA apt 패키지), 나머지는 사용자 권한. 약 30-60분 (PyTorch 내려받기, spconv 빌드)
source env.sh                     # 이후 매 터미널에서
```

첫 실행 시 spconv가 CUDA 커널 라이브러리를 JIT 컴파일하느라 `import` 에 수 분이 걸릴 수 있습니다(한 번만; 이후에는 캐시 사용).

`install_binary.sh`가 하는 일: (1) CUDA 13.1 최소 패키지 apt 설치, venv(`~/venv/lidar_detection`) 생성, PyTorch와 의존 패키지,
cumm/spconv 빌드 — 소스 설치 스크립트 `docs/installation.sh`의 1~4단계를 그대로 재사용(`BINARY_ENV_ONLY=1`), (2) `wheels/`의
pcdet wheel 설치, (3) `install/`의 실행 스크립트를 이 PC의 venv 파이썬으로 연결하고 `env.sh` 생성. CUDA가 이미 있으면
`SKIP_APT=1 bash install_binary.sh`.

## 3. 실행

소스 설치와 같은 명령이며 launch 파일 확장자만 `.xml`입니다.

```bash
source <배포판 폴더>/env.sh
ros2 launch lidar_perception_bringup perception_viz.launch.xml input:=packets      # 탐지 + 추적 + RViz, Ouster 원시 패킷 입력
ros2 launch lidar_perception_bringup perception.launch.xml                         # 탐지 + 추적, PointCloud2 입력
ros2 launch lidar_perception_bringup detection_only.launch.xml input:=packets      # 탐지만
ros2 launch lidar_perception_bringup detection_viz.launch.xml                      # 탐지 + RViz
```

launch 인자는 소스판과 같습니다: `input` (pointcloud | packets), `use_sim_time`, `ouster_metadata_path`, `pointcloud_qos`
(auto | reliable | best_effort), `output_rate_hz` (연동 출력 발행 주기 상한, 실수로 지정: `output_rate_hz:=2.0`).

bag 재생 시험: 다른 터미널에서 `source env.sh` 후 `ros2 bag play <bag> --loop`. 동작 확인 도구는 배포판에 포함되지 않으므로
`ros2 topic hz /detection/objects` 로 10 Hz 발행을 확인합니다.

## 4. 파라미터 변경

알고리즘 코드는 컴파일되어 있지만 파라미터는 모두 설정 파일에 있으며, 설치 후에도 그대로 편집할 수 있습니다.

| 파일 (배포판 폴더 기준) | 내용 |
|---|---|
| `install/lidar_perception_bringup/share/lidar_perception_bringup/config/detection.yaml` | 탐지 노드: 입력 토픽, 점수 임계값 `score_threshold`, 모델 설정 `model_config_path`, 체크포인트 `ckpt_path`, 출력 토픽, 점군 QoS |
| `.../config/tracker.yaml` | 추적 노드: 포즈 토픽, 방위 규약, 연동 출력 주기 `output_rate_hz`, 추적기 파라미터 |
| `install/lidar_perception_tracking/lib/python3.14/site-packages/lidar_perception_tracking/tracker/config/multi_object_tracker.yaml` | 추적기 내부 파라미터 (칼만 필터 공분산, 연관 게이트 등) |
| `.../config/ouster_packets.yaml` | 패킷 변환 노드: 패킷 토픽, 메타데이터 경로, 시각 기준 |
| `.../config/viz.yaml` | 시각화 노드 |
| `install/lidar_perception_detection/lib/python3.14/site-packages/lidar_perception_detection/cfgs/kriso_models/kriso_voxelnext_deploy.yaml` | 모델 추론 설정: 복셀 크기, 입력 범위, NMS 임계값, 후처리 |
| `.../cfgs/ckpt/*.pth` | 모델 체크포인트 (실측 전용 / 실측 + 합성). `detection.yaml`의 `ckpt_path`로 선택 |

yaml을 고친 뒤 노드를 다시 실행하면 적용됩니다. launch 인자(`input`, `pointcloud_qos`, `output_rate_hz`, …)는 yaml 값을
실행 시점에 덮어씁니다. 실행 중 변경은 `ros2 param set /lidar_detection_node score_threshold 0.4` 와 같이 ROS 2 파라미터로도
가능하며, 각 노드가 받는 파라미터 이름과 의미는 Doxygen 문서의 노드 설명에 있습니다.

## 5. 배포판 만들기 (개발자용)

오프라인판(B)은 먼저 wheel 모음을 만든 뒤 `OFFLINE_WHEELS`로 지정합니다 (한 번 만들어 두면 재사용):

```bash
source env.sh
bash tools/binary/make_offline_wheels.sh ~/offline_wheels        # torch 내려받기 + cumm/spconv fat wheel 빌드 (1~2시간)
OFFLINE_WHEELS=~/offline_wheels bash tools/binary/build_binary.sh # -> dist/lidar_detection_binary_offline_<...>.tar.gz
```


소스 설치가 동작하는 PC(venv에 torch, spconv, pcdet(editable)이 있는 상태)에서:

```bash
cd <저장소>; git checkout binary-release
source env.sh; pip install cython
bash tools/binary/build_binary.sh            # 결과: dist/lidar_detection_binary_<...>.tar.gz
```

`build_binary.sh`는 (1) 환경 변수 `LIDAR_DETECTION_BINARY=1`로 colcon 빌드 — 세 파이썬 패키지의 `setup.py`가 이 변수를 보고
Cython 확장 모듈을 빌드하고 `.py`를 설치하지 않음(`tools/binary/binary_build.py`), bringup은 CMake 옵션
`-DLIDAR_DETECTION_BINARY=ON`으로 XML launch만 설치 — (2) `tools/binary/build_wheel.py`로 pcdet 포크를 컴파일한 wheel 생성,
(3) 설치 스크립트와 문서를 모아 tar.gz로 묶습니다. 빌드 후 install space에 `.py`가 남아 있으면 스크립트가 실패하므로 소스
누락이 자동으로 검사됩니다.

## 6. 소스판과의 차이 요약

| | 소스 설치 (ros-lyrical 브랜치) | 컴파일 배포판 (binary-release 브랜치) |
|---|---|---|
| 받는 것 | git 저장소 (서브모듈 포함) | tar.gz 1개 |
| 노드 코드 | `.py` | `.so` (Cython) |
| launch | `.launch.py` | `.launch.xml` |
| OpenPCDet | 서브모듈 소스 → `pip install -e` | 컴파일 wheel |
| 실행 환경 | `docs/installation.sh` | `install_binary.sh` (같은 환경 단계 재사용) |
| 파라미터 | yaml / launch 인자 / `ros2 param` | 동일 |
| 코드 수정 | 가능 | 불가 (파라미터로 노출된 값만 변경) |
