# godot_clay 설명서

> 처음이면 [README](../README.ko.md) 부터 보세요. 여기는 모든 기능의 자세한 설명입니다.

Godot 4용 카메라 애드온입니다. 키를 찍어 만드는 달리 무브, 인물을 따라가는 팔로우 카메라, 달리 레일, 렌즈 mm, 더치(기울기), 핸드헬드 흔들림을 JSON 한 덩어리("카메라 블록")로 적고, 어느 프레임이든 같은 결과가 나오게 재생합니다.

- 카메라 수학은 CozyClay 3.2.2 (npm 패키지 `cozyclay`)의 카메라 코드를 GDScript로 옮긴 것입니다 (아래 "라이선스와 출처").
- 원래 godot_cartoon 프로젝트 안에 있던 것을, 다른 Godot 프로젝트와 에이전트가 쓸 수 있게 따로 떼어 냈습니다. godot_cartoon에 대한 의존은 없습니다.
- 결정적입니다. 모든 값이 프레임 번호의 순수 함수라서, 한 프레임만 뽑은 스틸과 처음부터 재생한 영상의 같은 프레임이 같습니다.
- CozyClay의 **룩**(재질, 무대 조명, 인형, 조형물, 효과)도 옮겨 두었습니다. 선택 사항이고, 부르지 않으면 카메라만 쓰는 지금까지의 동작과 출력이 그대로입니다 (아래 "CozyClay 룩").
- Godot 4.4 이상. 4.8에서 확인했습니다.

## 들어 있는 것

| 경로 | 내용 |
|---|---|
| `addons/godot_clay/cam_math.gd` | 카메라 무브 수학 (달리 그립 보간, 이징, 렌즈 mm ↔ 화각, 무브 이름 분류, 노이즈) |
| `addons/godot_clay/cam_follow.gd` | 팔로우 카메라, 레일 (스프링 적분, Catmull-Rom 레일) |
| `addons/godot_clay/cam_rig.gd` | 엔진. 카메라 블록을 읽어 프레임별 구도를 돌려줍니다 |
| `addons/godot_clay/clay_stage.gd` | 장면과 엔진을 잇는 다리 (아래 "장면이 구현할 인터페이스") |
| `addons/godot_clay/cam_io.gd` | 카메라 블록을 JSON 파일에 저장 (파일의 다른 내용은 한 글자도 안 바꿈) |
| `addons/godot_clay/cli/` | 창 없이 쓰는 CLI (구도 JSON, 스틸 PNG) |
| `addons/godot_clay/tool/` | 손으로 카메라를 잡는 대화형 툴 |
| `addons/godot_clay/bin/clay.sh` | 위 둘을 부르는 bash 래퍼 |
| `addons/godot_clay/look/` | CozyClay 룩 (선택): 재질 14종, 무대, 인형, 조형물, 효과 |
| `addons/godot_clay/motion/` | 모션 (선택): 큐 시트로 걷기·앉기·손 뻗기·보기, 내려받은 클립 재생 (아래 "모션") |
| `addons/godot_clay/motion3/` | 모션 3 (선택): CozyClay 3.3.10의 모션 엔진. 스펙(키, 스킬, 물건, 목표)을 자세로 바꾸고, 고치고, 남은 문제를 적어 줌 (아래 "모션 3") |
| `addons/godot_clay/rig/` | 리깅과 포즈 (선택): 뼈, 자동 웨이트, 컨스트레인트, IK, NLA, GLB·FBX (아래 "리깅과 포즈") |
| `addons/godot_clay/stage/` | 무대 (선택): CozyClay 3.3.10의 물건, 조명, 글자, 점토 오려내기 (아래 "무대") |
| `addons/godot_clay/shots/`, `export/` | 샷과 내보내기 (선택): 샷 문서, 말로 적는 구도, 컷 목록, 프롬프트, 스토리보드 (아래 "샷과 내보내기") |
| `demo/` | 데모 장면 (캡슐 배우 둘, 상자 몇 개)과 샘플 카메라 `demo/camera.json`, 룩 데모 `demo/look_demo.tscn` |
| `tools/` | 룩 비교 도구 (`look_compare/`), 반사용 방 굽기 (`bake_room/`) |
| `tests/` | CozyClay 대조 테스트, 엔진·툴 자체 테스트 |

## 다른 프로젝트에 설치

1. `addons/godot_clay` 폴더를 그 프로젝트의 `addons/` 아래에 그대로 복사합니다. 경로는 `res://addons/godot_clay` 여야 합니다 (스크립트들이 이 경로로 서로를 부릅니다).
2. 끝입니다. 에디터 플러그인이 아니라 라이브러리라서 "플러그인 켜기"는 필요 없습니다. `class_name` 도 쓰지 않으니 `preload` 로 불러 씁니다.
3. CLI와 툴을 쓰려면 Godot 실행 파일 위치를 알려 줍니다. 환경 변수 `GODOT`, 또는 프로젝트 폴더의 `.clay.env` 파일 (커밋하지 않는 셸 파일):

```bash
# <프로젝트>/.clay.env
: "${GODOT:=C:/path/to/Godot_v4.x-stable_win64_console.exe}"
: "${CLAY_DRIVER:=d3d12}"        # 필요할 때만: d3d12 | vulkan | opengl3
```

## 코드에서 쓰기

```gdscript
const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")

var rig := ClayRig.new()

func _ready() -> void:
    rig.fps = 24.0
    rig.load_file("res://shots/camera.json")          # 또는 rig.load_data(블록 배열 / { "camera": [...] })
    rig.subject_fn = func(id: String, f: int):         # "<id>" 가 프레임 f 에 어디 서 있는지
        return {"pos": my_actor_position(id, f), "yaw": my_actor_yaw(id, f)}

func show_frame(f: int) -> void:
    pose_my_scene(f)
    rig.apply_to($Camera3D, f)     # 이 프레임을 가진 블록이 없으면 false, 카메라는 건드리지 않음
```

- `rig.framing_at(f)` 는 `{ x, y, z, yaw, pitch, roll, mm }` (라디안) 또는 `null` 을 돌려줍니다.
- `subject_fn` 은 블록이 인물 id를 쓸 때만 필요합니다 (`who`, `anchor`, `aim`). 좌표만 쓰는 블록은 없어도 됩니다.
- `subject_fn(id, f)` 가 돌려줄 수 있는 형태:
  - `{ "x", "y", "z", "yaw", "ex", "ey", "ez" }` : 발 위치, 방향, 눈 위치를 64비트 실수로. 가장 정확합니다.
  - `{ "pos": Vector3 | [x, y, z], "yaw": 라디안, "eye": Vector3 | "eye_height": 미터 }`
  - `Vector3` (발 위치만), `null` (모르는 id)
- `yaw`: 인물은 땅 위에서 `(sin yaw, cos yaw)` 방향을 봅니다. 즉 `rotation.y = yaw` 일 때 로컬 +Z가 앞입니다. 눈 높이를 안 주면 발에서 1.58 m 위로 칩니다.
- **`subject_fn` 은 (id, f)의 순수 함수여야 합니다.** 팔로우·레일은 구간 첫 프레임부터 인물의 경로를 따라 스프링을 적분해 두고 프레임 번호로 읽습니다. 같은 f에 다른 답이 나오면 스틸과 영상이 달라집니다.

## 장면이 구현할 인터페이스

CLI와 툴은 장면 파일(`.tscn`)을 열고 그 **루트 노드**에서 아래 함수를 찾습니다. 전부 선택 사항입니다. 스크립트가 하나도 없는 장면도 됩니다 (정지 장면, 인물은 노드 이름으로 찾음).

| 함수 | 역할 | 없으면 |
|---|---|---|
| `clay_apply(f: int)` | 장면 전체를 프레임 f 상태로 만듭니다. 앞에 무엇을 보여 줬든 같은 f면 같은 그림이어야 합니다 | `--anim 이름` 으로 준 AnimationPlayer 애니메이션을 `f / fps` 초로 옮김. 그것도 없으면 정지 장면 |
| `clay_subject(id, f)` | 인물 id가 프레임 f에 서 있는 곳 (위 `subject_fn` 과 같은 형태, 순수 함수) | 인물을 Node3D로 봅니다. 범위의 모든 프레임에 `clay_apply` 를 한 번씩 불러 노드 위치를 기록해 둡니다. 느리고 32비트 정밀도 |
| `clay_subjects()` | 툴이 보여 줄 인물 목록 `["hero", ...]`, 또는 기록 방식용 `{ "hero": 노드나 NodePath }` | 블록에 적힌 id와 같은 이름의 노드를 찾음 (툴의 인물 목록은 비어 있음) |
| `clay_frame_range()` | `[첫 프레임, 마지막 프레임]` | 애니메이션 길이, 그것도 없으면 블록들의 범위 |
| `clay_fps()` | 초당 프레임 | 24 |
| `clay_camera()` | 쓸 `Camera3D` | 뷰포트의 현재 카메라, 없으면 장면의 첫 Camera3D, 그것도 없으면 새로 만듦 |
| `clay_targets()` | 이름 붙은 지점 `{ "door": [x, y, z] }` | 카메라 파일의 `"targets"` 만 사용 |
| `clay_cuts()` | 툴 타임라인의 샷 경계 `[f, ...]` 또는 `[{ "from", "id" }, ...]` | 카메라 파일의 `"shots"`, 없으면 샷 하나 |
| `clay_preview(light: bool)` | 툴에서 스크럽하는 동안 무거운 효과 끄기 | 체크박스가 안 보임 |

- 기록 방식의 Node3D 인물: 발 = 노드의 전역 위치, yaw = Y축 회전, 눈 = `ClayEye` 라는 자식 노드, 없으면 메타데이터 `clay_eye_height` (미터), 그것도 없으면 1.58 m.
- 혼자 움직이는 장면 (`_process` 재생, 자동 재생 애니메이션)은 CLI·툴이 몰고 있을 때 멈춰 있어야 합니다. 루트 노드에 메타데이터 `clay_driven` 이 `_ready` 전에 붙으니 `if has_meta("clay_driven"): return` 으로 확인하면 됩니다.
- 블록이 없는 프레임은 장면의 원래 카메라입니다. `clay_apply` 가 카메라를 움직이면 그 값이, 아니면 장면을 열었을 때의 카메라가 그대로 나옵니다.
- 전체 예시는 `demo/demo.gd` 입니다.

## 카메라 블록 레퍼런스

카메라 파일은 JSON입니다. 블록 배열 그대로이거나, `"camera"` 멤버를 가진 객체입니다. 객체에는 `"targets"`(이름 붙은 지점), `"cast"`(안 움직이는 인물 `{ "id": { "pos": [x, y, z] } }`), `"shots"`(툴 타임라인용)를 함께 둘 수 있고, 그 밖의 멤버는 무시합니다. 그래서 godot_cartoon의 `cues.json` 을 그대로 넣어도 됩니다.

```json
{
  "camera": [
    { "from": 0, "to": 96, "mode": "keys", "anchor": "hero", "interp": "dolly", "ease": "inout",
      "keys": [ { "f": 0,  "pos": [2.5, 1.6, 5],    "aim": "hero", "mm": 28 },
                { "f": 95, "pos": [-0.6, 1.5, 1.7], "aim": "hero", "mm": 50, "roll": 3 } ] },
    { "from": 96, "to": 168, "mode": "follow", "who": "walker", "distance": 2.6, "height": 1.45, "orbit": 140, "mm": 40 },
    { "from": 168, "to": 240, "mode": "rail", "path": [[-5, 1.4, 5], [-1, 1.6, 6], [4, 2.2, 4.5]],
      "aim": ["hero", "walker"], "mm": 30, "shake": 0.8 }
  ]
}
```

**단위.** 위치는 미터(월드 좌표, Y가 위), 각도는 도(`yaw`, `pitch`, `roll`, `orbit`), 렌즈는 36 mm 게이트를 16:9로 자른 기준의 초점거리 mm, 프레임은 정수.

**우선순위.** 블록은 `[from, to)` 구간의 카메라를 가집니다 (`to` 프레임은 포함하지 않음). 블록들이 겹치면 뒤에 적힌 것이 이깁니다. 어느 블록에도 안 들어가는 프레임은 장면의 원래 카메라입니다.

| 방식 | 키 |
|---|---|
| 공통 | `from`, `to`, `mode` (`keys` 기본 / `follow` / `rail`), `roll`: 도 또는 `[시작, 끝]` (더치), `shake`: 0..1 세기 또는 `{ "amp": m, "rot": 도, "freq": Hz, "seed": n }` (핸드헬드, 프레임 번호로 해시하므로 매번 같게 흔들림) |
| `keys` | `keys`: `{ "f", "pos": [x, y, z], "aim" 또는 "yaw" + "pitch", "mm", "roll"?, "ease"? }` 를 둘 이상 (하나면 고정 화면). `interp`: `dolly` (기본. 중심점 둘레로 거리·방위·높이를 보간, 가까운 쪽으로 돎) / `linear` (직선) / `flow` (키 셋 이상을 멈추지 않고 한 번에). `ease`: `inout` (기본) / `linear` / `in` / `out` / `smooth`. `anchor`: 달리의 중심. 인물 id, target 이름, `[x, z]`, `[x, y, z]` (기본: 첫 키와 끝 키가 보는 곳). `aim`: 주면 키가 카메라 몸을 옮기는 동안 머리는 이 대상을 따라봄 |
| `follow` | `who`: 인물 id. `distance` 3, `height` 1.6, `orbit` 0 (0 뒤, ±90 옆, 180 앞), `response` 0.7초 (클수록 묵직), `aim_response` 0.35초, `lead` 0.25초 (가는 방향을 앞서 봄), `aim_height` 1.35, `pitch_offset` 0, `max_speed` 2.8 m/s, `mm`: 숫자 또는 `[시작, 끝]` |
| `rail` | `path`: `[x, z]` 또는 `[x, y, z]` 를 둘 이상 (y는 그 지점의 크레인 높이). `height` 1.6 또는 `crane`: `[[t, 높이], ...]`. 바라보는 곳은 `aim` (대상을 봄) / `who` (+ `distance`, `distance_influence` 0.35: 그 인물과 거리를 유지하려 함) / 둘 다 없으면 레일 진행 방향 (`pitch` 도). `ease` (기본 `linear`), `timing`: `{ cuts, envelopes }` (CozyClay 속도 곡선), `response`, `aim_response`, `lead`, `max_dolly_speed` 4, `start`: `head` / `nearest`, `mm` |

`aim` 에 쓸 수 있는 값: `"인물 id"` (눈), `["id", "id"]` (가운데), `[x, y, z]`, `{ "ids": [...], "height": 월드 y, "dy": 미터 }`, target 이름.

키 전체 목록은 `addons/godot_clay/cam_rig.gd` 머리말에 있습니다.

## CLI (에이전트용, 창 없음)

```bash
# 구도만 JSON으로 (headless, GPU 안 씀, 몇 초)
bash addons/godot_clay/bin/clay.sh info --scene res://demo/demo.tscn --camera demo/camera.json --frames 0,48,95

# 같은 JSON + 프레임마다 PNG 한 장 (렌더링 필요. 창은 화면 밖에 뜸)
bash addons/godot_clay/bin/clay.sh stills --scene res://demo/demo.tscn --camera demo/camera.json \
     --frames blocks --out out/check --size 1280x720

# 대화형 카메라 툴
bash addons/godot_clay/bin/clay.sh tool --scene res://demo/demo.tscn --camera demo/camera.json
```

| 옵션 | 뜻 |
|---|---|
| `--project DIR` | Godot 프로젝트 폴더 (기본: 이 애드온이 들어 있는 프로젝트) |
| `--scene PATH` | 열 장면의 `res://` 경로 |
| `--camera FILE` | 카메라 파일 (툴은 이 파일에 저장) |
| `--frames SPEC` | `0,48,95` / `0..95` / `0..95:12` / `blocks` (기본: 블록마다 처음·중간·끝) / `keys` (모든 키 프레임과 블록 양 끝) / `all` |
| `--out DIR` | 스틸 저장 폴더. 파일 이름은 `<prefix>_f0048.png` (`--prefix`, 기본은 장면 이름) |
| `--size WxH` | 그림 크기 (기본 1920x1080) |
| `--json FILE` | 리포트를 파일로도 남김 |
| `--anim NAME` | `clay_apply` 없는 장면에서 쓸 애니메이션 이름 |
| `--first F --last F` | 장면이 범위를 안 줄 때의 프레임 범위 |
| `--driver NAME` | 렌더링 드라이버 (기본 `$CLAY_DRIVER`) |
| `-- 인자...` | 프로젝트에 그대로 전달 |

- 리포트(JSON)는 표준 출력으로, Godot 메시지는 표준 오류로 나갑니다. `clay.sh info ... 2>/dev/null | jq .frames` 처럼 쓰면 됩니다.
- 종료 코드: 0 정상, 2 입력 오류 (장면·파일 없음 등), 3 쓸 수 없는 블록이 있음 (리포트 `blocks[].error` 와 `errors` 에 이유).
- 환경 변수: `GODOT` (Godot 실행 파일, Windows는 `*_console.exe`), `CLAY_DRIVER`, `CLAY_WRAP` (그리는 Godot 앞에 붙일 명령. `bash <이 폴더>/tools/gpu_queue.sh` 를 적으면 그래픽 카드를 쓰는 프로그램이 줄을 서서 하나씩 돕니다), `CLAY_LIMIT` (제한 시간 초, 기본 300), `CLAY_SHOW=1` (스틸 창을 화면에 보이기).
- 스크립트 오류로 Godot이 안 끝나면 `CLAY_LIMIT` 초 뒤에 강제로 끝냅니다.
- Godot은 켜진 채로 다음 명령을 기다립니다 (`addons/godot_clay/bin/stay.sh`). `CLAY_STAY` 초(기본 600) 동안 일이 없으면 꺼지고, `CLAY_STAY=0` 이면 명령마다 새로 켭니다. `bash addons/godot_clay/bin/stay.sh end` 는 바로 끕니다. 장면이 `OS.get_cmdline_user_args()` 를 직접 읽으면 그 장면만 새로 켠 Godot에서 돕니다 (`ClayStage.user_args(self)` 를 쓰면 켜 둔 것에서 돕니다).
- **그릴 때마다 Godot을 껐다 켜지 않습니다.** `clay.sh` 는 저절로 켜 둔 것을 쓰지만, 직접 짠 스크립트를 `"$GODOT" --path ..` 로 돌리고 `quit()` 하면 고칠 때마다 새로 켜집니다. 직접 짠 것도 첫 그림부터 `stay.sh` 에 맡깁니다. 방법은 `AGENTS.md` 1절 "A script of your own" 에 있습니다. 고친 파일은 `Live.path` 를 거쳐 불러야 새로 읽습니다.
- `CLAY_PICTURES=webp` 면 이름을 엔진이 짓는 그림(`stills`, `draw` 등)이 무손실 WebP로 나옵니다. 기본은 `png` 이고 저장이 더 빠릅니다. `stage --out` 은 적은 확장자를 따릅니다.

리포트 한 프레임의 모양:

```json
{"f": 48, "authored": true, "block": 0, "mode": "keys", "focus": "hero", "focus_dist": 3.6458,
 "pos": [0.1805, 1.5484, 3.6328], "aim": [0.0005, 1.5501, 0.0001],
 "yaw": 2.836, "pitch": 0.026, "roll": 1.547, "mm": 39.34, "fov": 28.864, "fov_h": 49.169, "move": "orbit",
 "subjects": {"hero": {"screen": [0.5, 0.5], "dist": 3.637, "in_frame": true},
              "walker": {"screen": [-0.704, 0.441], "dist": 1.786, "in_frame": false}},
 "png": "C:/.../out/check/demo_f0048.png"}
```

| 필드 | 뜻 |
|---|---|
| `authored` | `true` = 블록이 만든 구도, `false` = 장면의 원래 카메라 (`block` 은 -1) |
| `pos`, `aim` | 카메라 위치와, 실제 시선 위의 한 점. `pos → aim` 이 카메라가 정말 보는 방향입니다 (스프링 지연과 핸드헬드 포함) |
| `focus`, `focus_dist` | 블록이 기준으로 삼는 대상과 거기까지의 거리 |
| `yaw`, `pitch`, `roll` | 도 |
| `mm`, `fov`, `fov_h` | 렌즈 mm, 세로 화각, 가로 화각 (도) |
| `move` | `keys` 블록에서 지금 구간의 무브 이름 (`push-in`, `orbit`, `crane-up`, ... CozyClay 분류) |
| `subjects` | 인물마다 눈이 화면 어디에 있는지 (`screen`: 왼쪽 위가 `[0, 0]`, 오른쪽 아래가 `[1, 1]`, 카메라 뒤면 `null`), 거리, 화면 안인지. **벽에 가렸는지는 모릅니다** |

직접 Godot을 부를 때는 인자 이름에 `clay_` 가 붙습니다 (프로젝트 자신의 인자와 겹치지 않게): `godot --headless --path <프로젝트> res://addons/godot_clay/cli/clay_cli.tscn -- clay_scene=res://x.tscn clay_camera=<파일> clay_frames=0,48`. 전체 목록은 `addons/godot_clay/cli/clay_cli.gd` 머리말.

### 배치: 샷 여러 개를 Godot 한 번으로

샷이 많으면 `batch` 로 명령 하나에 모아 이어서 그립니다.

```bash
bash addons/godot_clay/bin/clay.sh batch --batch jobs.json --json out/report.json
```

`jobs.json` 은 작업 배열입니다 (`{"jobs": [...]}` 도 됨). 작업 하나의 키는 `stills` 의 옵션과 같습니다.

```json
[{"scene": "res://demo/motion_demo.tscn", "camera": "C:/.../shots/s01a.json", "frames": "0..95", "size": "854x480",
  "out": "C:/.../out/s01a", "prefix": "s01a", "look": "interior", "extra": {"motion_sheet": "res://shots/s01a.json"}}]
```

- 키: `scene camera frames out prefix size look theme anim first last settle`. 빠진 키는 명령줄 옵션(`--size`, `--look` ...)이 기본값. `out` 이 없으면 PNG 없이 구도만 계산. 상대 경로는 프로젝트 기준 (`res://`), 그래서 절대 경로를 권합니다.
- 작업마다 장면을 새로 만들고 끝나면 해제합니다. 결과 PNG 는 따로 띄운 `stills` 와 바이트까지 같습니다.
- `extra` 는 장면이 `-- key=value` 로 받던 인자입니다. **장면은 `OS.get_cmdline_user_args()` 대신 `ClayStage.user_args(self)` 로 읽어야 합니다** (`const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")`). 단일 실행에서는 진짜 명령줄과 같은 값이라 어느 쪽에서든 동작합니다. 배치에서는 작업별 값이 들어옵니다.
- 실패한 작업(장면 없음, 카메라 파일 오류 ...)은 보고서에 `ok: false` 와 `error` 로 남고 다음 작업으로 넘어갑니다. 종료 코드는 작업들 중 가장 큰 값 (0 이면 전부 성공).
- 보고서: `{ batch, count, failed, jobs: [ 단일 실행 보고서 + { job, ok, seconds } ] }`.

## 카메라 툴

`clay.sh tool` 로 엽니다. 왼쪽이 그림, 아래가 타임라인, 오른쪽이 설정입니다.

| 조작 | 동작 |
|---|---|
| 그림에서 오른쪽 드래그 / 가운데 드래그 / 왼쪽 드래그 | 둘러보기 / 옆·위로 밀기 / 대상 둘레로 돌기 |
| `W A S D`, `Q E` | 앞뒤좌우, 아래위 (Shift 빠르게, Alt 천천히) |
| 휠 | 렌즈 mm |
| `K` | 키 찍기. 블록이 없으면 그 샷 전체에 새 블록 (팔로우에서는 "지금 화면으로 맞추기") |
| `X` / `,` `.` | 키 삭제 / 이전·다음 키 |
| `P` | 레일 점 추가 |
| `C` | 결과 카메라 ↔ 자유 카메라 |
| `Space`, `←` `→`, `Home` `End`, `PageUp` `PageDown` | 재생, 1프레임 (Shift 10), 블록 처음·끝, 이전·다음 샷 |
| `Z`, `G`, `Tab`, `M` | 이 샷만 보기, 3분할선, 패널 숨김, 소리 |
| `R` | 스틸 3장 (블록의 처음·중간·끝) → `out/godot_clay/<장면>/` |
| `Ctrl+S`, `Ctrl+Z` | 저장, 되돌리기 |

저장은 카메라 파일의 `"camera"` 멤버만 바이트 단위로 바꿔 끼웁니다. 파일의 나머지는 그대로이고, 직전 파일은 `<파일>.bak`, 툴로 처음 저장하기 전 파일은 `<파일>.bak_camtool0` 로 남습니다. 파일이 없으면 새로 만듭니다. 소리는 `-- clay_audio=<wav>` 로 줍니다.

## CozyClay 룩 (선택)

카메라와 별개로, 장면을 CozyClay처럼 보이게 하는 부분입니다. **부르지 않으면 아무것도 바뀌지 않습니다.** 카메라만 쓰는 프로젝트는 이 절을 건너뛰어도 됩니다. 코드는 전부 `addons/godot_clay/look/` 에 있습니다.

```gdscript
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const ClayFigure := preload("res://addons/godot_clay/look/clay_figure.gd")
const ClaySculpt := preload("res://addons/godot_clay/look/clay_sculpt.gd")
const ClayEffects := preload("res://addons/godot_clay/look/clay_effects.gd")

ClayLook.apply_stage(root)                                        # 스튜디오 룩: 조명 3개 + 바닥 + 배경, 재질 변환
ClayLook.apply_stage(root, {"preset": "golden", "theme": "dark"})  # 다른 조명
mesh.material_override = ClayLook.material("wood", "#c24a3b", "satin")
add_child(ClayLook.primitive("sphere", {"material": "metal", "finish": "gloss"}))
add_child(ClayFigure.build({"model": "y-bot-tpose", "pose": {"bones": {"rArm": [0.2, -0.3, -0.6]}}}))
add_child(ClaySculpt.build(recipe))
ClayLook.remove_stage(root)                                       # 원래대로
```

예제는 `demo/look_demo.tscn` 입니다 (F6). 재질 14종, 마감 3종, 마네킹, 대역 인형, 조형물, 연기가 한 무대에 있습니다. 숫자 1~8은 조명, T는 밝은/어두운 테마, P는 부위 색, A는 자동 색입니다.

### 재질

`ClayLook.material(이름, 색, 마감, 크기)` 가 ShaderMaterial을 돌려줍니다. 색을 안 주거나 기본 회색(`#c2c6c8`)이면 재질 고유의 색을 씁니다.

| 이름 | 무늬 | 비고 |
|---|---|---|
| `clay` | 없음 | 기본 |
| `wood` | 나뭇결 | 결이 가장 긴 변을 따라감 |
| `straw` | 짚 | 결이 가장 세워진 변을 따라감 |
| `stone`, `brick`, `concrete` | 돌, 벽돌, 콘크리트 | |
| `metal` | 헤어라인 | 반사 |
| `glass` | 없음 | 뒤가 굴절되어 보임, 그림자 없음 |
| `ceramic`, `plastic` | 없음 | 클리어코트 / 반사 |
| `rubber`, `paper` | 없음 / 종이결 | |
| `fabric`, `foliage` | 직물, 잎 | 광택막(sheen) |

마감은 `matte` `satin` `gloss` 이고 재질의 거칠기를 덮어씁니다 (metal + gloss = 크롬, glass + matte = 불투명 유리). 무늬는 UV가 아니라 물체 자체 좌표로 세 방향에서 입히므로 크기를 바꿔도 늘어나지 않습니다. `ClayLook.apply(mesh, {"material": "wood"})` 는 메시 크기까지 읽어서 결 방향을 정해 줍니다.

### 무대

`apply_stage(root, opts)` 는 `root` 아래에 `ClayStage` 노드를 만들어 키·필·림 조명, 바닥(격자 포함), WorldEnvironment를 넣습니다. 장면에 원래 있던 DirectionalLight3D와 WorldEnvironment는 꺼 두었다가 `remove_stage` 때 되돌립니다.

| 옵션 | 값 |
|---|---|
| `preset` | `studio`(기본) `day` `overcast` `golden` `dusk` `night` `interior` `stage` |
| `theme` | `light`(기본, 흰 바닥) / `dark`(회색 작업대). studio에서만 차이가 납니다 |
| `output` | `export`(기본, CozyClay가 내보내는 프레임과 같은 색) / `viewport`(편집 화면처럼 ACES 톤매핑) |
| `lighting`, `key_light` | 프리셋 값 덮어쓰기 (`sky` `ambient` `fill` `fog` `exposure` `shadowSoftness` …, `x` `y` `z` `intensity` `color`) |
| `deck`, `grid`, `shadows`, `shadow_distance` | 바닥 끄기, 격자 보기, 그림자 |
| `convert` | `true`(기본)면 장면의 기존 재질을 룩 재질로 바꿉니다. 아래 참고 |

CozyClay의 반구광·환경광·안개는 Godot 노드로는 같은 결과가 안 나와서 룩 셰이더 안에서 계산합니다. 그래서 **룩 재질을 쓴 메시만 CozyClay와 같은 빛을 받습니다.** `convert` 는 StandardMaterial3D를 같은 색의 clay로 바꿔 주고(알베도 텍스처는 유지), 노드에 메타 `clay_look = {material, finish, color}` 가 있으면 그 재질을 씁니다. 직접 만든 ShaderMaterial은 건드리지 않으므로 직사광만 받습니다. `clay_look_skip` 메타가 있는 노드도 건드리지 않습니다.

### 인형

`ClayFigure.build(spec)`:

- `model`: `proxy-figure`(기본, 뼈대 없는 캡슐 인형) / `y-bot-tpose` / `x-bot-tpose` / 파일 경로
- `posture`: `stand` `sit` `lie` (대역 인형만)
- `position`, `rot`(도), `scale`(키 배율), `tint`
- `pose`: `{"bones": {"lArm": [x, y, z], …}, "rootY": 0}`. 각도는 라디안이고 관절의 기본 자세에 더해집니다. 관절 이름 20개는 `ClayFigure.POSE_BONES`. 안 주면 팔을 내린 기본 자세입니다
- `part_colours`: `off` / `shaded` / `flat` (부위별 색. flat은 조명 없이 팔레트 색 그대로)

만든 뒤에는 `ClayFigure.apply_pose(figure, pose)`, `set_tint`, `set_part_colours` 로 바꿉니다.

마네킹 파일(Mixamo Y Bot / X Bot)은 이 저장소에 들어 있지 않습니다. `spec.models_dir`, `res://addons/godot_clay/models/`, 프로젝트 설정 `godot_clay/models_dir`, `$COZYCLAY/dist/models` 순서로 `<model>.fbx` 를 찾고, 없으면 대역 인형으로 대신하고 메타 `clay_figure_fallback` 에 이유를 적습니다.

### 조형물, 효과, 색

- `ClaySculpt.build(recipe)`: CozyClay의 sculpt 레시피(blob, loft, 곡면, 볼록 껍질, 디테일, 좌우 대칭, 흩뿌리기)를 그대로 받아 메시로 만듭니다.
- `ClayEffects.create(records, fps)` 후 `set_frame(f)`: `smoke` `exhale` `steam` `fire` `sparks` `dust` `rain` `snow` `trail`. 같은 프레임은 언제나 같은 그림입니다. 조명과 안개는 `apply_stage` 가 넘겨 주고, 나중에 추가한 효과는 `ClayLook.light_effects(root)` 를 한 번 부르면 됩니다.
- `ClayLook.apply_auto_color(root)`: 물체마다 id(노드 이름 또는 메타 `clay_id`)에서 정해지는 색으로 칠합니다. `ClayLook.auto_color_hex(id)` 는 CozyClay와 같은 색을 돌려줍니다.

### CLI

```bash
bash addons/godot_clay/bin/clay.sh stills --scene res://demo/demo.tscn --camera demo/camera.json --frames 48 --out out/x --look clay
bash addons/godot_clay/bin/clay.sh stills --scene res://demo/demo.tscn --camera demo/camera.json --frames 48 --out out/x --look golden --theme dark
```

`--look` 은 `clay`(= `studio`) 또는 조명 프리셋 이름입니다. 스틸을 그리기 전에 `apply_stage` 를 한 번 부르는 것과 같고, 리포트에 `"look"` 항목이 생깁니다. `--look` 이 없으면 룩 코드는 불러오지도 않습니다. `info` 에서는 무시됩니다.

### CozyClay와 비교한 결과

같은 장면, 같은 카메라로 CozyClay 3.2.2가 내보낸 프레임(640×360)과 픽셀 단위로 비교했습니다. 숫자는 채널 평균 차이(0~255)입니다. 비교 도구는 `tools/look_compare/`, 결과는 `out/look_compare/` (커밋하지 않음)에 있습니다.

| 장면 | 평균 차이 |
|---|---|
| 재질 14종 (도형 4개, studio) | 0.2 ~ 1.3 |
| 마감 4가지 조합 | 0.3 ~ 0.7 |
| 인형 + 조형물 + 연기 (studio, 밝은/어두운 테마), 부위 색 2종, 자동 색 | 0.3 ~ 0.6 |
| night, golden (CozyClay 쪽 접촉 음영을 끈 상태) | 0.6, 1.6 |
| golden, day (CozyClay 기본값: 접촉 음영 켜짐) | 2.2, 3.2 |

### 룩에서 같지 않은 것

- **접촉 음영(AO)이 없습니다.** CozyClay는 studio 외의 조명에서 화면 공간 음영을 한 번 더 곱합니다 (`ao` 0.6~1). 발밑과 접힌 곳이 CozyClay보다 밝게 나옵니다. 위 표의 마지막 줄이 그 차이입니다.
- **윤곽선이 없습니다.** CozyClay 편집 화면에만 있는 잉크 선이고, 내보낸 프레임에는 원래 없습니다.
- **조형물의 깎아내기(CSG)가 없습니다.** `op: subtract` 같은 부품은 그리지 않고 부모를 통째로 그립니다. 건너뛴 목록은 노드 메타 `clay_sculpt_skipped` 에 남습니다. 깎아내기는 "무대"(`stage/`)의 조형물에서 됩니다.
- 효과의 스포트라이트 조명과, 겹친 면의 깊이 순위(coplanar depth)는 옮기지 않았습니다.
- 그림자 가장자리는 Godot의 필터라서 조금 다릅니다 (가장자리 몇 픽셀). 가장 큰 차이가 나는 곳은 벽돌·짚처럼 무늬가 자잘한 재질의 텍스처 필터링입니다.
- 유리 뒤 굴절은 Godot의 화면 텍스처를 읽습니다. 유리 너머의 다른 유리는 보이지 않습니다.
- 반사 재질이 비추는 방(스튜디오 조명일 때)은 three.js의 RoomEnvironment를 미리 구워 넣은 것입니다 (`look/room_env.res`, 굽는 도구는 `tools/bake_room/`).
- 룩 자체에는 모션이 없습니다 (자세만). 걷기·클립 재생·IK는 아래 "모션" 의 `addons/godot_clay/motion/` 이 합니다.
- 룩 재질이 아닌 재질에는 반구광·환경광·안개가 적용되지 않습니다 (위 "무대" 참고).

## 모션 (클립 재생 + 절차적 연기)

`addons/godot_clay/motion/` 은 CozyClay 마네킹(또는 휴머노이드 뼈대를 가진 아무 모델)을 **큐 시트**로 움직입니다. 걷기, 앉기, 손 뻗기는 계산으로 만들고, 달리기나 제스처는 내려받은 클립을 재생합니다. 전부 프레임 번호의 순수 함수라서 아무 프레임이나 바로 뽑아도 처음부터 재생한 것과 뼈 하나까지 같습니다. 선택 사항이고, 부르지 않으면 카메라와 룩의 동작은 그대로입니다.

```bash
bash tools/fetch_anims.sh        # 클립 내려받기 (CC0, 한 번만. assets_src/anim/ 에 들어가고 커밋되지 않음)
bash addons/godot_clay/bin/clay.sh stills --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 0..470:10 --size 960x540 --out out/motion_demo/frames
python tools/motion_sheet.py out/motion_demo/frames out/motion_demo/sheet --cols 4 --per 16      # 콘택트 시트
bash addons/godot_clay/bin/clay.sh info --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 0,60,200,340
```

데모(`demo/motion_demo.tscn`)는 마네킹이 꺾인 길을 걸어가 의자에 앉고, 상자를 보고 손을 얹고, 엄지를 들고(클립), 일어나 달려가서(클립) 춤추는(클립) 20초짜리입니다. 큐 시트, 가구, 카메라 블록이 `demo/motion_demo.json` 한 파일에 있습니다 (`tools/make_motion_demo.py` 가 씀). 마네킹 파일은 CozyClay 설치본에서 읽으므로 `.clay.env` 에 `COZYCLAY` 가 있어야 합니다.

### 코드에서 쓰기

```gdscript
const ClayMotion := preload("res://addons/godot_clay/motion/clay_motion.gd")
var motion := ClayMotion.new()

func _ready() -> void:
    motion.setup(ClayMotion.load_sheet("res://shots/s01.json"), {}, self)   # cast 마다 마네킹을 self 아래에 만듦
    # 이미 있는 인물을 쓰려면: motion.setup(sheet, { "hero": $Hero })

func clay_apply(f: int) -> void:
    motion.apply(f)                      # 모든 인물을 프레임 f의 자세로

func clay_subject(id: String, f: int) -> Variant:
    return motion.subject(id, f)         # 카메라용: 발 위치, 방향, 눈 위치, 속도 (노드를 읽지 않는 순수 함수)
```

- 팔로우 카메라는 `rig.subject_fn = motion.subject` 한 줄이면 됩니다. `subject` 는 `{ x, y, z, yaw, ex, ey, ez, vx, vy, vz }` 를 돌려줍니다 (앉으면 눈 높이가 내려가고, 걷는 동안 상하 움직임도 들어갑니다).
- `setup` 은 인물이 장면 트리에 들어간 뒤에 불러야 합니다.
- `motion.actors["hero"].socket("handL")` : 지금 프레임의 손·머리·발 등의 월드 변환 (`root hips chest head handL/R elbowL/R shoulderL/R footL/R kneeL/R`).

### 큐 시트

godot_cartoon의 큐 시트와 같은 형식이고, 뜻이 같은 키는 이름도 같습니다.

```json
{ "fps": 24, "frames": [0, 470],
  "cast":     { "hero": { "pos": [-3.4, 0, 0.8], "yaw": 1.5708, "model": "y-bot-tpose", "tint": "#e9e2d6" } },
  "seats":    { "chair": { "pos": [1.0, 0, -0.6], "yaw": 0.45, "h": 0.46 } },
  "targets":  { "far": [9, 0, 3] },
  "surfaces": { "table": { "pos": [1.7, 0.3, -0.6], "size": [0.46, 0.6, 0.46], "yaw": 0.45 } },
  "cues": [
    { "f": 10,  "who": "hero", "move": [[-1.2, 0.9], [0.3, 0.2], "chair.front"] },
    { "f": 119, "who": "hero", "turn": 0.45 },
    { "f": 134, "who": "hero", "sit": "chair" },
    { "f": 158, "who": "hero", "look": "surface:table" },
    { "f": 170, "who": "hero", "reach": "L", "to": "surface:table", "contact": "top", "dur": 14, "hold": 26 },
    { "f": 224, "who": "hero", "do": "thumbs_up", "dur": 60 },
    { "f": 290, "who": "hero", "stand": true },
    { "f": 320, "who": "hero", "move": [[2.6, 1.3], "far"], "gait": "run" } ] }
```

- 좌표는 미터, 각도는 라디안. `yaw` 0 은 +Z 를 봅니다 (카메라의 `yaw` 와 같은 약속). 프레임 수로 적는 기본값은 24fps 기준이고 `fps` 에 맞춰 늘어납니다.
- `cast.<id>`: `pos` + `yaw`, 또는 `seat` (앉은 채로 시작). `model`, `tint`, `scale` 은 마네킹을 만들 때 쓰고, `idle` / `sit_idle` / `walk` 로 바탕 클립을 바꿉니다 (`""` 이면 끔).
- `seats.<name>`: `pos` 앉은 사람 엉덩이 바로 아래 바닥 점, `yaw`, `h` 좌면 높이 (기본 0.485), `feet`: `"flat"` / `"tucked"` / `[반 벌림, 앞으로]`. `"<seat>.front"` 는 앉기 전에 설 자리입니다.
- `surfaces`: 손을 얹을 수 있는 상자 (`pos` 는 상자 중심). `"surface:<name>"` 은 그 윗면 가운데입니다.
- 대상(target)으로 쓸 수 있는 것: `[x, y, z]`, `targets` 이름, `"<seat>.front"`, `"surface:<name>"`, 다른 인물 id (눈), `"<id>.<소켓>"`.

| 큐 | 뜻 |
|---|---|
| `{f, who, move: "대상" \| [x, z] \| [[x, z], ...], dur?, speed?, face?, lead?}` | 걷기. 모서리는 둥글게, 출발·도착은 부드럽게. 발 디딤을 길 위에 미리 정해 두고 다리를 거기에 풉니다: **디딘 발은 다음 걸음까지 그 자리에 그대로**입니다. 속도 기본 1.2 m/s, `face` 는 도착했을 때 볼 방향. 상체는 걷기 클립을 발 디딤에 맞춰 재생합니다 |
| `{f, who, move: ..., gait: "run"}` | 클립의 걸음으로 이동 (달리기 등 `_Loop` 클립). 클립 위상을 **이동한 거리**에 묶어서 가속·감속 중에도 발이 덜 미끄러집니다. `speed` (m/s) 를 안 주면 클립 고유 속도 |
| `{f, who, turn: yaw \| "대상", dur?}` | 제자리에서 두 걸음으로 돌기 (기본 14프레임). 100도 넘게 꺾이는 `move` 앞에는 이걸 먼저 |
| `{f, who, sit: "seat" \| {pos, yaw, h}, dur?}` | 앉기 (기본 30프레임). 먼저 `"<seat>.front"` 로 걸어가 등을 돌리고 서 있어야 자연스럽습니다 |
| `{f, who, stand: true, dur?}` / `{f, who, rise: 0..1}` | 일어서기 / 앉음(0)과 섬(1) 사이 높이에서 멈추기 |
| `{f, who, do: "클립", dur? \| until?, in?, out?, speed?, from?, amount?, legs?}` | 라이브러리 클립 재생. `in` / `out` 은 섞여 들어오고 나가는 프레임 (기본 6 / 8), `speed` 배속, `from` 시작 초, `legs`: `"plant"` (발은 디딘 자리에 두고 상체와 엉덩이 높이만 클립) / `"clip"` (다리도 클립). 안 주면 발이 거의 안 움직이는 클립은 `plant`, 아니면 `clip`. 반복 클립은 `until` / `dur` / 다음 `do` 까지, 이름이 `_RM` 으로 끝나는 클립은 인물을 실제로 옮깁니다 (루트 모션) |
| `{f, who, look: 대상 \| [yaw, pitch] \| null, dur?, body?, head?}` | 쳐다보기. 머리·목·가슴이 나눠 돌고 살짝 지나쳤다 돌아옵니다. `null` 은 정면. `body` 는 가슴이 맡는 몫 (기본 0.2) |
| `{f, who, reach: "L" \| "R" \| "both", to: 대상, dur?, hold?, out?, off?, contact?, straight?}` | 손 뻗기 (IK). `hold` 프레임 뒤, 또는 같은 팔의 다음 `reach` 나 `release` 에서 풀립니다. `contact: "top"` 은 손바닥을 그 아래 윗면에 평평하게 얹고, `"guard"` 는 지나가는 길에 윗면을 뚫지 않게만 합니다. `off` 는 몸 기준 오프셋 (x 는 팔마다 반대) |
| `{f, who, reach: "L", release: true, dur?}` | 손 놓기 |

하체 큐(`move turn sit stand rise`, 루트 모션 클립)는 한 번에 하나씩 실행됩니다. 앞의 것이 안 끝났으면 기다립니다. `who: "all"` 도 됩니다.

### 층

1. **클립**: Godot의 `AnimationPlayer` + `AnimationTree` (블렌드 트리). 프레임마다 각 클립을 `f / fps` 초로 옮기고(`seek_request`) `advance(0)` 을 부릅니다. 엔진 시간은 쓰지 않고, 클립 사이 블렌드 양도 프레임 번호로 정합니다. 바탕은 서 있는 idle, 앉은 idle, 걷기 클립이고 그 위에 `gait` 와 `do` 가 얹힙니다.
2. **하체**: 계획(`motion_plan.gd`)이 루트 위치·방향·엉덩이 높이와 발 디딤을 정하고, 다리는 디딘 자리에 2관절 IK로 풉니다. 다리가 안 닿으면 엉덩이가 내려갑니다.
3. **보기**, 4. **손**: 그 위에 머리와 팔을 돌립니다.

리타기팅은 Godot의 `BoneMap` + `SkeletonProfileHumanoid` 로 뼈 이름을 맞추고(Mixamo, Rigify `DEF-*`, 언리얼 이름을 자동 인식), 두 뼈대의 T 포즈 차이만큼 회전을 옮겨 **마네킹용 Animation 으로 구워서** 씁니다 (`motion_retarget.gd`). 에디터의 임포트 리타기팅은 `res://` 안의 파일에만 되고 마네킹의 기본 자세를 바꿔 버려서(룩의 FK 포즈가 그 자세 기준) 쓰지 않았습니다.

IK와 쳐다보기는 Godot 4.7의 `TwoBoneIK3D` / `LookAtModifier3D` 대신 닫힌 식 풀이를 씁니다. 그 노드들은 결과가 뼈대 갱신 중에만 잠깐 존재해서, 같은 프레임 안에서 다음 층(엉덩이 내리기, 발 방향, 손바닥 접촉, 소켓)이 읽을 수 없기 때문입니다. 시험 삼아 수동 갱신(`Skeleton3D.advance(0)`)으로 몰아 봤을 때는 목표를 따라가지 않았고, 원인은 더 파 보지 않았습니다.

### 클립과 라이선스

클립은 저장소에 들어 있지 않습니다. `bash tools/fetch_anims.sh` 가 받아 옵니다 (내려받기만 하고, 계정·업로드 없음, SHA-256 확인). 출처·주소·라이선스는 `THIRD_PARTY.md` 에 있습니다.

| 출처 | 라이선스 | 클립 |
|---|---|---|
| Quaternius, Universal Animation Library (Standard) | **CC0 1.0** (상업 이용 가능, 표시 의무 없음) | `A_TPose` `Crouch_Fwd_Loop` `Crouch_Idle_Loop` `Dance_Loop` `Death01` `Driving_Loop` `Fixing_Kneeling` `Hit_Chest` `Hit_Head` `Idle_Loop` `Idle_Talking_Loop` `Idle_Torch_Loop` `Interact` `Jog_Fwd_Loop` `Jump_Land` `Jump_Loop` `Jump_Start` `PickUp_Table` `Pistol_Aim_Down` `Pistol_Aim_Neutral` `Pistol_Aim_Up` `Pistol_Idle_Loop` `Pistol_Reload` `Pistol_Shoot` `Punch_Cross` `Punch_Enter` `Punch_Jab` `Push_Loop` `Roll` `Roll_RM` `Sitting_Enter` `Sitting_Exit` `Sitting_Idle_Loop` `Sitting_Talking_Loop` `Spell_Simple_Enter` `Spell_Simple_Exit` `Spell_Simple_Idle_Loop` `Spell_Simple_Shoot` `Sprint_Loop` `Swim_Fwd_Loop` `Swim_Idle_Loop` `Sword_Attack` `Sword_Attack_RM` `Sword_Idle` `Walk_Formal_Loop` `Walk_Loop` |
| Quaternius, Universal Animation Library 2 (Standard) | **CC0 1.0** | `Chest_Open` `ClimbUp_1m_RM` `Consume` `Farm_Harvest` `Farm_PlantSeed` `Farm_Watering` `Hit_Knockback` `Hit_Knockback_RM` `Idle_FoldArms_Loop` `Idle_Lantern_Loop` `Idle_No_Loop` `Idle_Rail_Call` `Idle_Rail_Loop` `Idle_Shield_Break` `Idle_Shield_Loop` `Idle_TalkingPhone_Loop` `LayToIdle` `Melee_Hook` `Melee_Hook_Rec` `NinjaJump_Idle_Loop` `NinjaJump_Land` `NinjaJump_Start` `OverhandThrow` `Shield_Dash_RM` `Shield_OneShot` `Slide_Exit` `Slide_Loop` `Slide_Start` `Sword_Block` `Sword_Dash_RM` `Sword_Regular_A` `Sword_Regular_A_Rec` `Sword_Regular_B` `Sword_Regular_B_Rec` `Sword_Regular_C` `Sword_Regular_Combo` `TreeChopping_Loop` `Walk_Carry_Loop` `Yes` `Zombie_Idle_Loop` `Zombie_Scratch` `Zombie_Walk_Fwd_Loop` |

- 큐에는 클립 이름을 그대로 쓰거나 짧은 이름을 씁니다 (`addons/godot_clay/motion/clips.json` 의 `aliases`): `idle`=Idle_Loop, `walk`=Walk_Loop, `walk_formal`=Walk_Formal_Loop, `jog`=Jog_Fwd_Loop, `run`=Jog_Fwd_Loop, `sprint`=Sprint_Loop, `sit_idle`=Sitting_Idle_Loop, `sit_talk`=Sitting_Talking_Loop, `talk`=Idle_Talking_Loop, `call`=Idle_Rail_Call, `thumbs_up`=Yes, `no`=Idle_No_Loop, `dance`=Dance_Loop, `interact`=Interact, `pick_up`=PickUp_Table, `fold_arms`=Idle_FoldArms_Loop, `phone`=Idle_TalkingPhone_Loop, `crouch`=Crouch_Idle_Loop, `crouch_walk`=Crouch_Fwd_Loop, `carry`=Walk_Carry_Loop, `push`=Push_Loop, `throw`=OverhandThrow, `drink`=Consume, `roll`=Roll_RM, `jump`=Jump_Start, `land`=Jump_Land, `fall`=Jump_Loop, `drive`=Driving_Loop, `swim`=Swim_Fwd_Loop.
- **손 흔들기(wave) 클립은 이 두 묶음에 없습니다.** 데모는 엄지 들기(`Yes`), 달리기(`Jog_Fwd_Loop`), 춤(`Dance_Loop`)을 씁니다.
- 짧은 이름은 클립 이름을 보고 붙였습니다. 87개를 전부 눈으로 확인하지는 않았으니 (확인한 것: `Idle_Loop Walk_Loop Jog_Fwd_Loop Sitting_Idle_Loop Idle_Talking_Loop Interact Yes Idle_Rail_Call Dance_Loop`) 처음 쓰는 클립은 스틸로 먼저 보세요.
- Mixamo 클립은 쓰지 않았습니다 (Adobe 계정이 필요하고 원본 파일 재배포가 금지). 마네킹 모델 자체는 지금처럼 CozyClay 설치본에서 읽습니다.
- 클립이 없어도 됩니다. 걷기·앉기·보기·손 뻗기는 그대로 되고 `do` 와 `gait` 만 빠집니다 (경고가 나옵니다). 마네킹 파일이 없으면 프록시 인형이 길을 따라 미끄러집니다.
- 다른 클립 파일(.glb, T 포즈로 서 있는 휴머노이드)을 더하려면 `clips.json` 의 `sources` 에 파일을 적습니다. 그 파일의 애니메이션 이름으로 바로 재생됩니다.

### godot_cartoon에서 가져온 것

만든 사람의 다른 프로젝트인 godot_cartoon `project/acting/` 에서 필요한 부분만 가져와 23개 뼈 전용 리그 대신 휴머노이드 뼈대에 맞췄습니다. 파일마다 머리말에 출처가 있습니다.

| godot_cartoon | 여기 | 내용 |
|---|---|---|
| `motion.gd` | `motion/motion_plan.gd` | 하체 계획: 발 디딤 걷기, 제자리 돌기, 앉기·일어서기·중간 높이. 의자 굴리기, 무릎 꿇기, 옆걸음, 컷(warp)은 뺐고, 클립이 몰고 가는 구간(`gait`, 루트 모션)을 더했습니다 |
| `rig.gd` 의 `two_bone` | `motion/motion_ik.gd` | 2관절 IK |
| `actor.gd` 의 큐 분류, look, `_reach_layers`, `eye_world`, 소켓 | `motion/motion_actor.gd` | 쳐다보기, 손 뻗기 층, 카메라용 눈 위치 |
| `hand_contact.gd`, `surface.gd` | `motion/motion_surface.gd` + `motion_actor.gd` 의 접촉 | "이 점 아래 가장 높은 윗면"을 물어 손바닥을 얹고 뚫지 않게 함. 손 메시 꼭짓점 대신 손바닥 한 점으로 잽니다 |

### 모션의 한계

- 얼굴이 없는 마네킹이라 숨쉬기·눈 깜빡임·시선(눈동자)·입 모양은 없습니다. 숨쉬는 움직임은 idle 클립에 들어 있는 만큼만 보입니다.
- 손가락은 클립이 주는 대로입니다. 손 모양(쥐기, 가리키기), 물건 잡기·들기, 소품을 손에 붙이는 큐는 없습니다 (`socket()` 으로 직접 붙일 수는 있음).
- godot_cartoon의 `act` (타자, 마우스, 글씨, 운전), 자세(`pose`) 15종, 팔 자세 24종, 표정(`mood`), 의자 굴리기, 무릎 꿇기, 옆걸음, 컷(`warp`)은 옮기지 않았습니다.
- 손 접촉은 손바닥 한 점 기준입니다. 손가락 끝이나 팔뚝이 모서리를 스칠 수 있고, 벽에서 밀어내기(`wall`)는 없습니다. 표면은 똑바로 선 상자뿐이고 테이크 동안 움직이지 않는다고 봅니다.
- 걷기는 한 가지 걸음입니다. 뒷걸음, 옆걸음, 계단, 경사는 없습니다. 장애물을 피하지 않으니 길은 직접 적어야 합니다.
- `gait` (달리기)와 `legs: "clip"` 구간에서는 발이 클립을 따르므로 약간 미끄러질 수 있고, 그 구간이 시작하고 끝나는 몇 프레임 동안 디딘 발과 클립의 발 사이를 섞습니다. 발이 고정되는 것은 `move` (걷기), `turn`, `sit` / `stand` 와 `legs: "plant"` 입니다. 미끄러짐 양은 재지 않았습니다 (스틸로만 확인).
- 카메라용 눈 높이는 계획에서만 계산합니다. 클립이 몸을 숙이거나 웅크려도 (`Crouch_*`, `Roll`) 반영되지 않습니다.
- 리타기팅은 양쪽이 T 포즈로 서 있다고 가정합니다. A 포즈로 저장된 뼈대는 팔 각도가 어긋납니다. 팔다리 비율이 많이 다른 모델은 손이 몸에 닿는 동작에서 어긋날 수 있습니다.
- 루트 모션 클립(`_RM`), `reach: "both"`, `straight`, `guard`, 다른 인물의 소켓을 대상으로 삼기, 인물 여럿, 프록시 인형, 24가 아닌 fps 는 코드는 있지만 테스트가 없습니다.
- 클립은 장면을 열 때마다 굽습니다 (쓰는 클립만, 데모 기준 1초쯤). 디스크 캐시는 없습니다.
- 다리가 아예 닿지 않는 자세(앉은 채로 엉덩이가 크게 움직이는 클립 등)에서는 발이 디딘 자리에서 떨어집니다.

## 모션 3 (CozyClay 3.3.10의 모션 엔진)

`addons/godot_clay/motion3/` 은 CozyClay 3.3.10의 모션 엔진(`src/motion3`, `src/motion`)을 GDScript로 옮긴 것입니다. 사람이 쓴 **스펙**(JSON: 키, 스킬, 물건, 목표)을 받아서 프레임마다의 자세로 바꾸고, 고칠 수 있는 문제는 고치고, 남은 문제를 적어 줍니다. 위의 큐 시트 모션(`motion/`)과는 따로이고, 부르지 않으면 아무것도 달라지지 않습니다. 같은 스펙이면 늘 같은 결과이고, 모든 프레임은 번호만으로 정해집니다.

```bash
bash addons/godot_clay/bin/clay.sh motion --spec demo/motion3_demo.json                              # 계산하고 결과만 (창 없음)
bash addons/godot_clay/bin/clay.sh motion --spec demo/motion3_demo.json --out out/motion3_demo       # 스틸도 (기본 9장)
bash addons/godot_clay/bin/clay.sh motion --spec s.json --figure man --view 215 --frames 0..240:24 --out out/s --take out/s.take
bash addons/godot_clay/bin/clay.sh motion --spec s.json --repair 4                                   # 제안된 고침을 하나씩 해 보고 나아지는 것만 남김
```

표준 출력의 JSON: `summary`(한 줄 요약), `qa.groups`(무엇이 어느 프레임에서 얼마나 어긋났고 어떻게 고치면 되는지), `qa.goals`(목표를 이뤘는지), `fixed`(엔진이 스스로 고친 것), `observations`, `timeline`, `notes`(보낸 스펙에서 바로잡은 것). `--repair N` 을 주면 제안된 고침(`patch`)을 최대 N바퀴 직접 해 보고 전체가 나아진 것만 남깁니다. 무엇을 바꿨는지는 `repair.applied`, 고쳐진 스펙은 `repaired` 에 있습니다. 스펙이 잘못됐으면 종료 코드 2이고, `error` 에 틀린 곳을 전부 적습니다.

### 스펙

```json
{ "model": "x-bot-tpose", "size": 1,
  "scene": [
    {"id": "torch", "renderer": "empty", "pos": [0.28, 0.86, 1.78]},
    {"id": "stick", "renderer": "cylinder", "parent": "torch", "pos": [0.28, 0.86, 1.78], "size": [0.035, 0.42, 0.035]},
    {"id": "flame", "renderer": "sphere", "parent": "torch", "pos": [0.28, 1.27, 1.78], "size": [0.08, 0.12, 0.08]} ],
  "spec": {
    "schema": "cozyclay.motion-spec.v1", "fps": 24, "frames": "auto",
    "use": [
      {"skill": "standIdle", "f0": 0, "args": {"at": [0, 0], "heading": 0}},
      {"skill": "walkTo", "f0": 8, "args": {"to": [0, 1.4], "steps": 3}},
      {"skill": "reachGrip", "f0": 70, "args": {"anchor": "handle", "side": "l", "define": {"kind": "object", "object": "torch", "local": [0, 0.1, 0]}}},
      {"skill": "walkTo", "f0": 130, "args": {"to": [-1.3, 0.3], "steps": 5}}
    ],
    "objects": {"torch": {"prop": "handleGrip", "grab": 90}},
    "goals": [{"name": "들고 갔다", "moved": "object:torch", "by": 0.8, "at": [180, 230]}]
  } }
```

- 위치는 m, 각도는 도, `yaw` 0은 +Z. `model` 은 `x-bot-tpose`, `y-bot-tpose` 또는 아래처럼 들여온 뼈대. `size` 는 몸 크기(0.5, 1.5 …)이고, 발은 바닥에 손은 목표에 맞게 다시 계산됩니다.
- 다른 인물이 같이 있으면 요청에 `"people": [{"id": "anna", "take": "out/anna.take", "position": [1, 0, 0], "yaw": 180}]` 를 더합니다. 그 사람의 어깨를 잡거나(`{"kind": "person", "person": "anna", "bone": "LeftArm"}`), 그 사람 몸을 뚫지 않는지 봅니다. 스틸에는 그 사람도 자기 테이크대로 움직이며 같이 나옵니다.
- 스킬 10가지: `standIdle walkTo reachGrip sitInSeat exitCar flip smokeCigarette hitReaction throwObject catchObject`. 필드 이름과 뜻은 `motion3/skills/info.gd`, `motion3/schema/fields.gd` 에 있습니다. 스킬 없이 `keys` 만 써도 됩니다.
- 스펙의 필드와 스킬 설명은 원본과 같습니다. 여기서 더한 것은 걷기의 `turnFrom`(언제부터 몸을 돌릴지), 손가락 모양 `"rest"`(힘 뺀 손), `fix.easeGrip`(아래) 셋뿐입니다.

### 바로 쓰는 움직임 다섯 가지 (`demo/moves/`)

파일을 복사해서 숫자만 바꾸면 됩니다. 모두 스펙 하나로 끝나고, 두 몸(X Bot, Y Bot)에서 문제 0개입니다.

| 파일 | 움직임 | 쓰는 법 |
| --- | --- | --- |
| `walk_turn.json` | 걸으면서 왼쪽으로 돌고 멈춤 | `walkTo` 하나에 `heading: [0, 90]`, `turnDistance` |
| `turn_on_spot.json` | 제자리에서 반 바퀴 | 발을 하나씩 옮기는 `keys` |
| `sit_stand.json` | 의자에 앉았다가 일어섬 | `keys` 와 `checks.supports` |
| `arms_up.json` | 두 팔을 머리 위로 들었다 내림 | `aswing_l/r`, `abend_l/r` |
| `take_hold.json` | 잔을 집어 들었다가 제자리에 놓음 | `reachGrip` 과 `objects` 의 `grab`, `keys`, `release` |

`bash tests/motion3/run.sh moves` 가 이 다섯을 원본과 견주고(크기 0.5와 1.5에서도), 디딘 발이 얼마나 미끄러지는지와 무릎·팔꿈치가 몇 도까지, 어느 쪽으로 굽는지를 따로 재서 적습니다.

| 움직임 | 문제 | 디딘 발: 한 프레임 / 딛는 내내 | 앞뒤 프레임보다 튄 거리: 몸 / 손가락 | 무릎 | 팔꿈치 | 팔꿈치가 밖으로 돌아간 각 |
|---|---|---|---|---|---|---|
| 걸으며 돌기 | 0 | 0.7 / 0.8 mm | 22 / 6 mm | 6~74° | 11~36° | 8° |
| 제자리 돌기 | 0 | 0.0 / 0.0 mm | 19 / 2 mm | 6~45° | 11~18° | 0° |
| 앉았다 일어서기 | 0 | 0.0 / 0.0 mm | 9 / 9 mm | 6~88° | 8~88° | 28° |
| 두 팔 들기 | 0 | 0.0 / 0.0 mm | 10 / 14 mm | 16~19° | 11~21° | 0° |
| 잔 집기 | 0 | 0.0 / 0.0 mm | 11 / 80 mm | 17~18° | 2~90° | 26° |

두 몸 가운데 더 나쁜 쪽을, 그린 프레임만이 아니라 테이크 전체에서 잰 값입니다. 한계는 무릎 160°, 팔꿈치 150°, 밖으로 돌아간 각은 `posture.gd` 의 50°입니다 (팔꿈치가 35° 넘게 굽었을 때만 잽니다). 잔 집기의 손가락 값은 손을 오므리다가 잔에 닿는 자리로 한두 프레임 만에 옮겨 가는 것이고, 원본도 똑같이 합니다. `"fix": {"easeGrip": true}` 를 넣으면 9 mm가 됩니다 (아래 "원본에 없는 것 두 가지").

### 견본 모션 네 가지 (`sample_motions.gd`)

`Samples.spec_of("walk", {"x": 0, "z": 0, "rot": 30})` 이 그 자리에 선 인물의 스펙을 만들어 줍니다. 걸어 들어오기 `walk`, 돌아서 걸어오기 `walk_turn`, 백플립 `back_flip`, 걸어와서 백플립 `walk_flip`. CozyClay의 견본 전부이고, 모두 CozyClay가 자기 스킬로 직접 만든 것입니다(AGPL). 녹화한 모션이나 Mixamo는 들어 있지 않습니다.

### 원본에 없는 것 두 가지 (기본은 꺼져 있거나, 말만 해 줌)

- **손가락이 미끄러지듯 감기기**: 스펙에 `"fix": {"easeGrip": true}` 를 넣습니다. 원본은 손이 다가가는 동안 이미 주먹을 쥐어서 손가락이 물건 속에 들어가 있다가, 잡는 프레임에 한 번에 물건 표면으로 옮기고, 놓을 때도 한 번에 폅니다. 켜면 손이 가는 동안 손가락이 펴지고, 물건 바깥에서 감싸며 닫힙니다. 놓을 때는 거꾸로 합니다. 숫자(4~12)를 쓰면 편 손이 다 닫히기까지 적어도 그만큼 프레임이 걸립니다 (`true` 는 5).
  - 손가락이 한 프레임에 튀는 거리: 잔 집기에서 65 / 80 mm(X Bot / Y Bot)가 9 / 9 mm로 줍니다.
  - 손가락이 잔 속으로 들어가는 깊이: 원본은 37~48 mm입니다. 잔의 **옆면**을 잡으라고 쓰면(`reachGrip` 의 `define.local` 이 `[-0.03, 0.11, -0.008]`) 4 mm / 1 mm가 되고, QA에도 새로 걸리는 것이 없습니다.
  - 잔의 **한가운데**를 잡으라고 쓰면(`demo/moves/take_hold.json`) 손바닥부터 잔 속으로 18 mm 들어가므로 손가락 뿌리도 거기까지는 들어갑니다. 이때 QA는 잡기 직전 3프레임에 `CONTACT` 를 적습니다. 원본 QA가 그때까지 잔의 한가운데까지의 거리를 재는데, 손가락은 이제 잔 바깥에 있기 때문입니다. 옆면을 잡게 하면 없어집니다.
  - 손, 팔, 물건, 자리 잡은 뒤의 쥔 모양은 그대로입니다. 손가락 뼈가 있는 모델(X Bot, Y Bot, 불러온 캐릭터)에서만 보입니다. 3.3의 인형 일곱 가지는 손이 벙어리장갑 모양으로 굳어 있어서 차이가 없습니다. `fixed.easeGrip` 에 어느 프레임을 바꿨는지 적습니다. 계산은 잡는 물건 하나에 0.6초까지 더 걸립니다.
- **팔 힌트**: 결과의 `arms` 에 사람 팔처럼 보이지 않는 구간을 적습니다(`posture.gd` 의 기준: 너무 접힘, 들린 채 접힘, 팔꿈치가 밖으로 돌아감). 팔은 바꾸지 않고 `qa` 에도 넣지 않습니다. `armw_*` 만 0에서 1로 바꿔 손을 들면 손이 어깨를 곧장 지나가면서 팔이 접히는데, 이때는 고치는 키(`key`: 중간 프레임, `armw_*` 1, 가슴 앞의 한 점)도 같이 적어 줍니다. 그대로 `keys` 에 더하면 됩니다.

`bash tests/motion3/run.sh own` 이 이 둘을 확인합니다.

### 코드에서

```gdscript
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Player := preload("res://addons/godot_clay/motion3/player.gd")

var r := Motion3.compile_file("res://shots/s01.json")      # 또는 Motion3.compile({"spec": {...}, "scene": [...]})
print(Motion3.summary(r))                                 # 한 줄 요약, 스펙이 틀렸으면 그 까닭
var player := Player.new()
player.setup(r.take, $Figure, {"torch": $Torch})       # 인물과, 움직일 물건들
player.apply(48)                                           # 48프레임의 자세. 순서는 상관없음
```

- 계산해서 바로 저장하려면 `Motion3.store(경로, 요청)` 을 씁니다(키를 솎습니다. "다 만든 모션 고치기"를 보세요). 이미 만든 테이크는 `Motion3.save_take(경로, take)` 로 그대로 저장하고 `Motion3.load_take(경로)` 로 읽습니다. 크기를 바꾼 몸의 테이크도 읽은 쪽에서 그 몸을 다시 만듭니다. 들여온 뼈대의 테이크는 먼저 `import_character` 를 불러야 합니다.
- `player.setup` 은 잘되면 빈 글자, 안 되면 까닭을 돌려줍니다.
- 인물이 없으면 `rig_model.gd build("x-bot-tpose", {"look": "man", "size": 1})` 이 만들어 줍니다. 모양은 `cube block box capsule stick man woman`.
- 자기 뼈대를 가진 모델은 `Player.import_character(node, "이름")` 으로 들여옵니다. Mixamo, Unreal 5, VRM, Unity 휴머노이드, Rigify, CC4, Daz Genesis 8·9의 뼈 이름을 알아보고, 크기와 비율을 재서 그 몸에 맞게 계산합니다. 돌려받은 `model` 을 스펙의 `model` 에 씁니다. 몰라보는 이름은 `{"humanoid": {"Hips": "내_골반", ...}}` 로 알려 줍니다.
- 장면 하나로 쓰려면 `motion3/motion_stage.tscn` 에 `spec_file` 만 넣으면 됩니다 (`demo/motion3_demo.tscn`).

### Hair and cloth that swing

`addons/godot_clay/swing/swing.gd` adds locks (`add_chain`) and cloth (`add_sheet`) to a skeleton as extra bones. The whole take is worked out at once, then shown by frame number.
They keep off the body, off the floor and off the sheets they lie on; `wind` blows on them.

```gdscript
var sw := preload("res://addons/godot_clay/swing/swing.gd").new(skeleton)
var bones := sw.add_chain("lock", points, "Head")     # points from the root to the tip, in the pose with the arms down; skin your mesh to these bones
sw.wind = Vector3(1.0, 0.0, 0.4)                      # metres a second
sw.bake(poses)                                        # one [local turns of all joints, place of the hips] a frame
sw.show(12.0)
```

The skeleton needs Mixamo's joint names (Hips, Spine, Head, LeftArm ..) without a prefix. The body is a set of rounded cones made for a figure of about 1.75 m: `shape()` changes one.
`tests/test_swing.gd` is a small working example.

### The compiled part (optional, 3 to 8 times faster)

The calculations that take most of the time (posing the body, the search for the elbow, closing fingers, how near the body comes to itself and to things,
the curves of a walk) exist twice: in GDScript, and in Rust under `native/clay_rs`. **Everything works without the Rust part**: where the library is
missing or was built for other scripts, the same numbers are worked out in GDScript, only slower. Both ways give the same movement to the last bit.

```bash
bash native/build.sh -j 4             # needs Rust (https://rustup.rs); about a minute; close every Godot that runs this project first
bash tests/motion3/run.sh native      # both ways against each other; says so and stops where nothing is built
CLAY_NATIVE=0 godot --headless ...    # this run without the library
```

- The library for Windows is in the repository, so nothing has to be installed there. `build.sh` makes one for the computer it runs on, beside `addons/godot_clay/native/native.gd`,
  and writes into `native/built.txt` which sources it was made from. Linux and macOS are written down in `clay_rs.gdextension` but were never tried.
- In a script: `preload("res://addons/godot_clay/native/native.gd").core() != null` says whether it is in use.
- Seconds for one take, first run, on a busy computer (all in GDScript as it was before / GDScript now / with the library / CozyClay 3.3.10 in Node):
  `walk_turn` 2.6 / 1.9 / 0.46 / 0.87, `sit_stand` 2.2 / 2.2 / 0.31 / 0.39. The five takes of the film `truck`: 66 / 36 / 11 (no counterpart in Node).
- Changing one of these calculations means changing both. `native.gd` and `native/clay_rs/src/lib.rs` carry the same `VERSION`: raise it in both when
  what is handed over changes, so that an old library is left alone.

### 다 만든 모션 고치기

| 파일 | 하는 일 |
|---|---|
| `key_edit.gd` | 손에 든 물건이나 문짝의 키 하나를 넣고, 옮기고, 지웁니다. `Motion3.key_object(요청, r, {"objectId": "cup", "frame": 60, "pos": [..], "rot": [..]})` 가 키가 들어간 새 요청을 돌려주니 그대로 다시 `compile` 하면 됩니다. |
| `thin.gd` | 없어도 되는 키를 솎습니다. 키가 적으면 손으로 고치기 쉽습니다. 하나씩 빼 보고 문제가 늘지 않을 때만 뺍니다. 테이크를 저장할 때 합니다(아래). |
| `edit_carry.gd` | 자르고 빠르게 한 편집을 새로 만든 테이크로 옮깁니다. `onto(옛 테이크, 새 테이크)`. |
| `patch_guard.gd` | 고칠 것이 한 번에 너무 많은지(`too_broad`), 아주 작은 변화인지(`small_key`) 알려 줍니다. |
| `repair_watch.gd` | 고치고 다시 만드는 일을 세다가, 더 해도 나아지지 않으면 어느 테이크를 남길지 말해 줍니다. 만들 때마다 프로그램을 새로 켠다면 `state()` 를 파일에 적어 두고 `of()` 로 이어 갑니다. |

**테이크를 저장하면 먼저 고쳐 보고, 그다음 키를 솎습니다 (원본과 같음).** `clay.sh motion --take 파일`, `Motion3.store(경로, 요청)`, 요청의 `"install": true` 가 그렇습니다. 계산만 할 때는 둘 다 하지 않습니다.

- 고치기: QA가 찾은 문제마다 제안된 고침을 해 보고 나아지는 것만 남깁니다. 그 자리에 테이크가 아직 없으면 두 번까지, 있으면 한 번 돕니다. 지난번에 아무것도 나아지지 않았고 문제도 그대로면 건너뜁니다. `"repair": false` 로 끄고, `--repair N` 이나 `"repair": {"rounds": N}` 으로 횟수를 정합니다. 몇 번 돌았고 무엇을 바꿨고 몇 초 걸렸는지는 결과의 `summary` 와 `repair` 에 나옵니다.
- 솎기: QA는 "자세가 달라졌다"를 재지 않아서 손으로 잡은 자세도 빠질 수 있습니다. 팔을 휘두르는 견본에서는 키 9개 중 6개가 빠지고 주요 관절이 평균 10 cm 움직였습니다. 어느 키가 빠졌고 얼마나 움직였는지는 결과의 `summary` 와 `thinned` 에 나옵니다.

**모든 키를 지키려면 요청에 `"thin": false` 를 넣으세요.** `"thin": {"within": 0.02}` 는 평균 2 cm 넘게 움직이는 키를 남기고, `"protect": [24, 48]` 은 그 프레임의 키를 남깁니다(둘 다 원본의 요청에는 없는 것). 원본은 10초까지만 솎는데, 여기서는 계산이 다섯 배쯤 느려서 50초까지 합니다. 시간이 다 되면 결과에 그렇게 적힙니다.

이미 있는 테이크보다 나을 때만 바꾸려면 `"install": "ifClean"` 을 씁니다. 손으로 자세 잡기(`posing/`)는 이 길을 지나지 않아서 키가 빠지지 않습니다.

### CozyClay 프로젝트에서 가져오기

```gdscript
const Source := preload("res://addons/godot_clay/motion3/take_source.gd")
for m in Source.open("res://my_project.json"):                 # 프로젝트나 장면 파일 안에 모션이 있는 인물마다 하나
    var r := Source.load_source(m.source, m.get("rig"))        # {"take": ...} 또는 {"error": 까닭}
```

CozyClay는 구운 뼈가 아니라 스펙과 그때의 장면을 저장합니다. 여기서 다시 계산하면 같은 모션이 나옵니다. 자르고 빠르게 한 편집, 테이크에 합쳐 둔 손 고침, 다른 크기의 몸, 프레임마다 뼈를 직접 적은 트랙(`raw_track.gd`), 들여온 인물의 뼈대도 읽습니다. 아직 합치지 않은 손 고침은 `Source.fixes_of(m.fixes, 프레임 수)` 가 `posing/ik_keys.gd` 에 바로 쓸 수 있는 층으로 돌려줍니다. 카메라와 장면의 물건은 가져오지 않습니다.

### 살펴보고 재기

| 파일 | 하는 일 |
|---|---|
| `describe.gd` | 스펙에 무엇을 쓸 수 있는지: `describe("essentials")` 는 한눈에, `describe("objects")` 나 `describe("skills", "walkTo")` 는 자세히(형식, 예, 주의할 점). 원본의 영어 글 그대로이고, 여기서 더한 것에는 "ours"라고 적혀 있습니다. |
| `report.gd` | 결과를 몇 줄로 줄이거나(`brief_of`), 정한 크기(바이트) 안에 중요한 것부터 담습니다(`fit`). |
| `delta.gd` | 두 테이크의 QA를 견줘 풀린 것, 새로 생긴 것, 나빠진 것을 셉니다. |
| `beats.gd` | 테이크를 여섯 장으로 보여 준다면 어느 프레임인지(`of(r)`: 잡고 놓는 때, 가장 빠른 때, 문제가 가장 큰 때), 손 높이와 거리의 곡선(`trace_series`). |
| `sightline.gd`, `shot_framing.gd` | 카메라와 인물 사이를 무엇이 가리는지, 테이크 내내 가만히 서서 인물을 다 담는 카메라는 어디인지. 물건은 상자로 봅니다(원본은 편집기의 메시로도 잽니다). 다른 모양이면 `solids` 에 직접 넣습니다. |
| `views.gd` | 확인용 카메라: 이름(`front` `side` `three-quarter` `top`)과 프레임들을 주면 보고 싶은 것(손, 물건, 닿는 점; 없으면 몸 전체)과 지나간 자리(`trail_points`)가 다 들어오게 세웁니다. 보는 것이 자기 크기보다 멀리 가면 따라갑니다(`camera_at`). `depth_views` 는 앞뒤 거리가 숨지 않게 가로질러 보는 카메라를 하나 더합니다. `pose(cam)` 이 `Camera3D` 의 자리, `fovDeg` 가 세로 화각입니다. |

### 저장된 테이크의 물리 (`physics_view.gd`)

`PhysicsView.view(take, records)` 로 한 번 재 두고 `marks(v, f)` 를 부르면, 편집기가 테이크 위에 그릴 것이 숫자로 나옵니다: 무게 중심과 그 상태(`inside` 발 위, `outside` 발 밖, `air` 공중, `supported` 의자나 바닥이 받침), 발이 딛고 있는 땅의 모서리, 공중에 뜬 구간에서 엉덩이가 지난 길과 중력대로라면 지났을 포물선(`float` 이면 떨어지지 않고 떠 있는 것), 스프링에 매달린 것의 끝이 지나온 자리. 모두 QA가 쓰는 함수로 재므로 QA의 판정과 같습니다. 그리는 부분은 없습니다. `physics_frames.gd motion_of` 는 저장된 테이크를 QA가 읽는 모양으로 되돌리고, `object_tracks` 는 여러 인물의 테이크가 움직이는 물건을 한데 모읍니다.

### 손으로 자세 잡기 (`motion3/posing/`)

화면 도구가 아니라 계산 부분만 있습니다. 손잡이를 끌면 팔다리가 따라오고(`ik.gd`, `ik_drag.gd`), 손가락을 굽히고(`fingers.gd`), 테이크 위에 고친 키를 얹고(`ik_keys.gd`), 손발을 한 구간 동안 한곳에 붙이고(`range_pin.gd`), 두 자세 사이를 만들고(`between.gd`), 몸이 자기 몸이나 남, 물건을 뚫는 곳을 찾고(`capsules.gd`, `blockers.gd`), 그 움직임이 실제로 가능한지 재 봅니다(`physics_review.gd`).

자세 하나를 통째로 다루는 것은 `pose_ops.gd` 입니다. `flip(rig)` 은 왼쪽과 오른쪽을 바꾸고, `copy(rig)` 와 `paste(rig, clip, {"reversed": true})` 는 다른 몸에도 붙이며(엉덩이 높이는 몸집에 맞춥니다), `t_pose(rig)` 는 뼈대의 처음 자세로 돌립니다. 붙일 때 그 자리에 그대로 두거나(`stay_in_place`, 기본) 지금 보는 쪽을 보게(`face_as_now`) 할 수 있습니다. 키로 저장할 자세라면 `unkeyed(ik)` 를 함께 넘기세요. 키에 담기지 않는 뼈(윗가슴, 발가락)를 그대로 두어서, 화면에 보이는 자세가 곧 저장되는 자세가 됩니다.

### 원본과 대조한 결과

`tests/motion3/` 이 CozyClay 3.3.10의 원본 코드를 Node에서 돌리고, 같은 입력을 여기서 계산해 숫자를 견줍니다. 허용 오차는 위치 1e-4 m, 각도 0.01°이고 문제의 종류와 개수는 같아야 합니다.

```bash
bash tests/motion3/run.sh                     # 전부
bash tests/motion3/run.sh pose qa fix:2/6     # 고른 것만, fix는 여섯으로 나눈 것 중 둘째만
bash tests/motion3/run.sh refs                # 원본 쪽 숫자만 먼저 (Node만 씀, Godot은 안 켬)
```

| 세트 | 무엇을 | 경우 | 가장 큰 차이 (위치) |
|---|---|---|---|
| `joints` | 관절 하나하나: 두 마디 풀기, 발과 손목 방향, 손가락 | 320 | 0.001 mm |
| `hands` | 손이 몸을 뚫지 않게 하는 계산 | 132 | 0.003 mm |
| `pose` | 한 프레임의 자세 | 132 | 0.014 mm |
| `channels` | 키 사이를 잇는 곡선 | 220 | 숫자와 글이 같음 |
| `compile` | 키만 쓴 스펙의 모든 프레임 | 2000 | 0.012 mm |
| `qa` | 문제 찾기: 종류, 개수, 크기, 프레임 | 112 | 숫자와 글이 같음 |
| `fix` | 스스로 고치기 (자기 몸 뚫음, 미끄러짐, 급한 움직임 …) | 테이크 417: exact 368, other 4, unstable 45 | exact는 0.1 mm 안, unstable은 최대 218.4 mm |
| `spec` | 스펙 읽기와 바로잡기, 틀린 스펙의 안내문 | 887 | 숫자와 글이 같음 |
| `pipeline` | 스펙에서 테이크까지 전부: 공개된 예제 4개, 스킬 10가지, 일부러 망친 스펙 | 테이크 88: exact 38, other 0, unstable 50 | exact는 0.1 mm 안, unstable은 최대 0.5 mm |
| `repair` | 제안된 고침을 해 보고 고르기 | 4752 | 숫자와 글이 같음 |
| `rigs` | 다른 뼈대 들여오기와 크기 바꾸기 | 74 | 0.003 mm |
| `take` | 테이크 만들기, 고친 키 얹기, 합치기 | 72 | 0.008 mm |
| `figure` | 3.3의 인형 7가지 | 250 | 0.001 mm |
| `player` | 인물에 얹어 재생하기, 크기 0.5와 1.5, 두 사람 | 91 | 0.010 mm |
| `moves` | 움직임 다섯 가지를 두 몸과 두 크기에서: 관절 전부 | 20 | 0.004 mm |
| `posing` | 손으로 자세 잡기 | 4036 | 0.076 mm |
| `texts` | 도움말, 줄인 결과, 견준 결과의 글; 카메라와 가림, 곡선 | 15876 | 1 mm로 반올림한 곡선까지 같음, 카메라 0.001 mm |
| `source` | CozyClay 프로젝트에 저장된 모션 열기 | 179942 | 0.0005 mm / 0.003° |
| `samples` | 견본 모션 네 가지를 두 몸과 세 자리에서: 관절 전부 | 206993 | 0.0024 mm |
| `kept` | 테이크를 저장할 때 저절로 하는 고치기와 솎기: 인물 11명을 네 번씩 | 44 | 같은 고침, 같은 키 |
| `views` | 확인용 카메라: 테이크 19개에서 뽑은 760장, 보기 목록 67 | 85365 | 0.065 mm, 화각 하나만 반올림 경계에서 0.01° |
| `pose_ops` | 자세 통째로 뒤집기, 두 몸 사이에 복사해 붙이기, T포즈: 자세 160개, 여러 선택으로 | 55215 | 0.0004 mm / 0.0002° |
| `physics` | 저장된 테이크의 물리: 테이크 35개의 모든 프레임에서 무게 중심, 딛고 있는 땅, 공중 구간, 스프링 끝의 자취, 물건 상자 | 51511 | 0.0015 mm |
| `tools` | 저장하는 계산 25, 물건 키 204, 키 솎기 24, 편집 옮기기 640, 고침 살피기 127 + 2700 | 22921 | 숫자와 글이 같음 |

부동소수점의 마지막 자리가 갈림길이 되는 테이크가 있습니다. Godot의 `Vector3` 는 32비트, JavaScript의 수는 64비트라서, 원본에서 두 가지 고침이 백만분의 일까지 비긴 자리에서는 어느 쪽을 고를지가 달라질 수 있습니다. 원본도 관절을 1 µm 흔들면 다른 답을 냅니다. 그래서 `fix` 와 `pipeline` 은 마지막 줄에 세 가지를 따로 셉니다.

- **exact**: 원본과 같은 테이크.
- **other take of the original**: 원본이 1 µm 흔들렸을 때 내는 다른 테이크와 같음.
- **unstable in the original**: 원본 스스로 흔들리는 폭 안에 있음. 그 폭보다 멀면 실패입니다.

**뒤의 두 가지는 원본과 같지 않습니다.** 원본이 스스로 흔들리는 만큼보다 더 멀지 않다는 것까지만 확인한 것입니다. 가장 먼 것은 `leaps3 x retime` 이 218 mm, `leaps3 x all` 이 36 mm이고, 나머지는 10 mm 안쪽입니다. 이름은 테스트에 고정 목록(`EXPECTED`)으로 적혀 있습니다. 불안정한 것은 지금 얼마나 떨어져 있는지도 같이 적혀 있어서, 목록에 없는 테이크가 여유를 필요로 하거나 목록의 테이크가 더 멀어지면 실패합니다.

- 담배 테이크 네 개는 "불꽃과 담배 끝의 틈 0 cm"에서 가장 먼 프레임의 번호만 다릅니다. 틈이 늘 6.1e-8 m라 마지막 비트가 번호를 고릅니다 (`test_pipeline.gd` 의 `LAST_BIT`).
- `repair` 의 `good limbs y` 는 안내문에 적힌 심한 정도 한 군데가 23.36이 아니라 23.32입니다. 원본도 1 µm 흔들면 똑같이 23.32라고 적습니다. 실행할 때 이름이 출력됩니다.
- 오래 걸리는 테이크 다섯은 평소 대조에서 빠지고 이름이 출력됩니다: `pipeline` 의 `pickup` 둘(원본에서 36초, 77초), `fix` 의 `chaos6 y all`, `kept` 의 `good limbs y` 와 `tempo y`. `LONG=1 bash tests/motion3/run.sh fix pipeline kept` 으로 돌립니다. 하나씩 돌려 본 결과: `good pickup y` 는 관절이 0.002 mm 안에서 같고 프레임 번호 네 개만 원본이 1 µm 흔들렸을 때처럼 다름, `chaos6 y all` 은 원본이 1 µm 흔들렸을 때의 테이크와 같음, `tempo y` 는 같음. `spoiled pickup 2 x` 와 `good limbs y` 는 3분 안에 끝나지 않아 **아직 견주지 못했습니다**. 여기서는 한 스레드로 원본의 약 5배가 걸립니다.

### 원본과 다르게 한 것

- 팔 흔적의 해시는 키가 처음 적힌 프레임을 씁니다 (원본은 소수로 옮겨진 프레임).
- `fix/clear.gd`: 발에서 가장 가까운 면이 상자의 윗면이나 아랫면이면 옮기지 않습니다.
- 아무것도 바꾸지 않는 고침 제안은 보내지 않습니다.
- `--repair` 는 원본처럼 시간이 다 되면 새 시도를 멈춥니다. 그래서 바쁜 컴퓨터에서는 덜 고쳐질 수 있습니다. 한 번 계산이 원본보다 느려서 기본 시간을 20초에서 100초로 늘렸습니다. 요청에 `"repair": {"rounds": 4, "limitMs": 200000, "hintLimitMs": 200000}` 처럼 적어 바꿀 수 있습니다.
- 손가락 모양 `"rest"`, 걷기의 `turnFrom`, `fix.easeGrip` 은 여기서 더한 것입니다. 쓰지 않으면 결과는 원본과 같습니다.
- 걷기의 `firstHeel`(첫걸음 발꿈치가 떠오르는 시간, 원본 0.35)과 `firstLift`(첫걸음 발을 뒤로 차올리는 높이, 원본 1)도 같습니다. `act.gd` 로 쓴 사람은 0.7과 0.35를 씁니다. 원본 값으로는 서 있던 사람의 첫걸음이 튀어 보입니다.
- 뼈대의 `cache.steep_feet`(발을 세게 밀 때 발이 뒤집히지 않음)과 `cache.easy_arms`(늘어뜨린 팔과 뻗는 팔 사이가 비틀리지 않음)는 연기하는 사람에게만 켜집니다. 스펙을 그대로 계산할 때는 꺼져 있습니다.
- y-bot의 각진 겉모양(`block`)은 36 cm짜리 모서리 두 개를 원본은 19칸, 여기서는 18칸으로 자릅니다. 모양은 같고 가슴과 두 어깨의 꼭짓점 수만 다릅니다.
- 손으로 자세 잡기의 몇 자리와 테이크 `support` 의 손가락 한 마디는 원본 스스로도 흔들립니다. 이름은 `test_posing.gd` 의 `UNSTABLE`, `test_take.gd` 의 `STEPS` 에 적혀 있습니다.
- 잘못된 스펙 가운데 원본이 예외로 죽는 것(`null` 인 스펙이나 물건, 몇 km 떨어진 `walkTo`, 잡을 수 없는 `catchObject`)은 여기서는 이유를 적은 거절입니다.
- 들여온 뼈대의 발끝(`Toe_End`)은 원본처럼 바닥에 맞춰 놓은 계산용 점이라, 모델 파일의 발끝 뼈와 2 mm쯤 다를 수 있습니다. 나머지 관절은 같습니다.
- 원본의 자세 계산은 WASM과 JS 두 벌이 있습니다. 여기 것은 JS 쪽과 맞춥니다.
- `pose_ops.gd` 는 손가락까지 모든 뼈를 뒤집고 붙입니다. 원본은 Auto Pose가 아는 30개 관절만 다루어서, 주먹 쥔 손을 뒤집으면 손가락은 그대로 남습니다. 두 쪽이 다 아는 관절은 결과가 같습니다. 짝이 없는 옆쪽 뼈(왼쪽 허리의 총집 같은 것)는 제 자세를 지킵니다.
- 손으로 자세 잡기는 m 단위입니다. 원본의 뼈대는 cm이고 0.01배 된 그룹 아래에 있어서, 저장된 키를 읽을 때 `ik_keys.gd from_json` 이 바꿉니다.
- 이 Godot의 JSON 해석은 소수의 마지막 자리가 틀릴 때가 있어서 `js.gd parse` 를 씁니다 (스펙 id와 해시가 원본과 같아야 하므로).

### 옮기지 않은 것

| 원본 | 까닭 |
|---|---|
| `motion3/bricks/` 18개 중 15개, `motion3/hybrid-hint.js`, `motion/pose-fill.js` | AI 모델이 키와 키 사이를 채우는 부분 (따로 정하기로 함). 나머지 셋에서는 키 솎기에 쓰는 구간 찾기만 `spans.gd` 로 옮김 |
| `poser/` (`ui/pose-ops.js` 빼고) | AI 모델(Auto Pose, 83 MB)이 손잡이 몇 개로 온몸 자세를 만드는 도구. 이 안의 좌우 뒤집기, 자세 복사, T포즈로 되돌리기(`ui/pose-ops.js`)는 AI 없이 `posing/pose_ops.gd` 로 옮김 |
| `physics-overlay.js`, `physics-overlay.jsx` | 물리 겹쳐 보기를 그리는 부분: 공, 관, 점과 그 색. 그릴 숫자는 `physics_view.gd` 가 냄 |
| `motion3/compile-job.js`, `compile-worker.js` | 편집기가 계산을 뒤에서 돌리는 장치. 무엇을 고치고 솎을지 정하는 규칙은 `clay_motion3.gd` 로 옮김 |
| `motion3/compiler/pose-wasm.js` | 같은 계산을 웹에서 빠르게 하는 WebAssembly. 결과는 같음 |
| `motion/` 의 타임라인, 고르기, 재생 시계 | 편집기 화면 |
| `src/motion-v4` 의 `rig`, `measure`, `qa`, `render` | AI 대화창이 자바스크립트로 트랙을 직접 쓰고 재는 도구. 그렇게 만든 트랙을 읽는 부분은 옮김 |
| `solid-shape.js` | 편집기의 메시로 가림을 재는 부분 |

### 원본과 여기

| CozyClay 3.3.10 | 여기 (`addons/godot_clay/motion3/`) |
|---|---|
| `motion3/pipeline.js`, `spec-store.js`, `correct.js`, `lenient.js`, `use-shape.js`, `auto-spec.js`, `poses.js`, `walk-plan.js`, `search.js`, `timeline.js`, `probes.js`, `load.js`, `people.js` | 같은 이름의 `.gd` (`-` 는 `_`) |
| `motion/sample-motions.js` | `sample_motions.gd` |
| `motion3/repair.js`, `repair-tune.js`, `hint-check.js` | `repair.gd`, `repair_tune.gd` |
| `motion3/key-edit.js`, `edit-carry.js`, `patch-guard.js`, `thin.js`, `repair-watch.js` | 같은 이름의 `.gd`; 자유 구간 찾기(`bricks/fill-*.js` 의 일부)는 `spans.gd` |
| `motion3/schema/fields.js`, `motion3/skills/*.js` | `schema/fields.gd`, `skills/*.gd` (`impact.js` → `hit.gd`) |
| `motion3/describe.js`, `docs.js`, `schema/{types,topics,brief,spec-examples}.js` | `describe.gd`, `schema/{types,topics,brief}.gd` |
| `motion3/report.js`, `delta.js`, `install-verdict.js`, `beats.js`, `sightline.js`, `shot-framing.js`, `views.js` | `report.gd`, `delta.gd`, `beats.gd`, `sightline.gd`, `shot_framing.gd`, `views.gd` |
| `domains/motion/take-source.js`, `motion-v4/track/{codec,literal}.js` | `take_source.gd`, `raw_track.gd` |
| `motion3/compiler/*.js` | `compiler/*.gd` |
| `motion3/qa/*.js`, `motion3/fix/*.js` | `qa/*.gd`, `fix/*.gd` |
| `motion3/rigs/*.js`, `character-import.js` | `rigs/*.gd`, `player.gd import_character` |
| `motion3/take*.js`, `playback.js`, `character-playback.js` | `take.gd`, `take_edit.gd`, `take_baked.gd`, `player.gd` |
| 3.3의 인형 (`rig-figure`, 겉모양 7가지) | `rig_model.gd`, `figure/*.gd` |
| `motion/ik.js`, `fix-keys.js`, `fix-weight.js`, `ik-key-json.js` | `posing/ik.gd`, `posing/ik_keys.gd` |
| `motion/fingers.js`, `ik-drag.js`, `range-pin.js` | `posing/fingers.gd`, `posing/ik_drag.gd`, `posing/range_pin.gd` |
| `motion/fix-collisions.js`, `far-box.js`, `collision-blockers.js`, `contact-project.js`, `ground.js` | `posing/capsules.gd`, `posing/blockers.gd`, `posing/contact.gd` |
| `motion/pose-breakdown.js`, `placement-keys.js` | `posing/between.gd` |
| `poser/ui/pose-ops.js` | `posing/pose_ops.gd` |
| `motion3/physics-frames.js`, `object-tracks.js` | `physics_frames.gd` |
| `motion3/physics-view.js`, `physics-trail.js` | `physics_view.gd` |
| `motion/physics-{review,surface,support}.js`, `center-of-mass.js` | `posing/physics_review.gd` |

## 글로 쓰는 몸짓 (CozyClay에 없는 것)

걷기, 앉기, 돌아서기, 보기를 짧은 코드로 씁니다. 움직임을 직접 써도 되고, 찍은 영상에서 읽어 와도 됩니다. 같은 입력이면 늘 같은 결과입니다.
쓰는 법과 예제는 [acting.md](acting.md) 에 있습니다.

| 하는 일 | 파일 (`addons/godot_clay/`) |
|---|---|
| 서기, 앉기, 걷기, 돌아서기, 보기, 손 뻗기를 글로 쓰기 | `motion3/act.gd`, `motion3/written.gd` |
| 숨, 무게 옮기기, 늘어뜨린 팔, 무릎 | `motion3/life.gd`, `motion3/knees.gd`, `motion3/room.gd` |
| 시선: 눈이 먼저 가고 머리가 따라감, 상대의 두 눈과 입을 오감, 눈 깜빡임 | `motion3/gaze.gd` |
| 한국어나 간단한 영어 대사에 맞춘 입 모양 (소리 파일이 있으면 소리에 맞춤) | `motion3/speech.gd` |
| 찍은 영상에서 사람 읽기 | `motion3/footage.gd`, `clay.sh perform` |

영상에서 읽은 사람은 카메라에 보인 만큼만 맞습니다. 옷이나 다른 사람에 가린 팔다리는 짐작이고, 보고서(`notes`, `warnings`)에 적힙니다.

## 리깅과 포즈 (Blender의 기본 기능)

`addons/godot_clay/rig/` 은 Blender에서 하던 리깅을 Godot 안에서 합니다: 뼈 만들기, 자동 웨이트, 커브, 컨스트레인트, IK, 포즈 복사·뒤집기, NLA 레이어, 다른 캐릭터 불러오기와 GLB 내보내기. 에디터 플러그인이 아니라 스크립트 묶음이고, 모두 프레임 번호의 순수 함수입니다 (같은 입력이면 같은 바이트). 단위는 미터와 도, +Y 가 위, +Z 를 봅니다.

```bash
bash addons/godot_clay/bin/clay.sh rig check  --sheet demo/rig_demo.json                      # 무엇이 안 되는지, 어느 뼈가 무엇인지, 동작마다 숫자
bash addons/godot_clay/bin/clay.sh rig build  --sheet hero.json --out out/bones.json          # 뼈만 (.json / .glb / .tscn)
bash addons/godot_clay/bin/clay.sh rig bind   --sheet hero.json --out out/hero.glb            # 스킨까지
bash addons/godot_clay/bin/clay.sh rig export --sheet hero.json --out out/hero.glb            # 동작까지
bash addons/godot_clay/bin/clay.sh stills --scene res://demo/rig_demo.tscn --camera demo/rig_demo.json --frames 1..281:20 --out out/rig_demo
```

데모(`demo/rig_demo.tscn`)는 메시 없는 뼈 목록에서 시작합니다. 스킨과 웨이트를 만들고, 다리는 각도 제한이 있는 IK로 발을 따라가며, 걷고, 제자리에서 돌고, 의자에 앉고, 두 팔을 듭니다. 전부 `demo/rig_demo.json` 한 파일입니다. 두 번째 시트 `demo/rig_hold.json` 은 손이 기둥을 짚은 채 몸이 내려갔다 올라오다가, 올라오는 도중에 손을 놓습니다 (IK → FK). 두 파일은 `python demo/make_rig_demo.py` 가 씁니다.

```bash
bash addons/godot_clay/bin/clay.sh stills --scene res://demo/rig_demo.tscn --camera demo/rig_hold.json --frames 1..132:6 --out out/rig_hold -- rig_sheet=res://demo/rig_hold.json
```

### 시트

```json
{ "bones": [ { "name": "hips", "head": [0, 0.96, 0], "tail": [0, 1.08, 0] },
             { "name": "thigh.L", "head": [0.095, 0.93, 0], "tail": [0.095, 0.5, 0.012], "parent": "hips" } ],
  "symmetrize": true,
  "skin":    { "grain": 0.017, "blend": 0.009, "sizes": { "hips": [0.105, 0.115, 0.8], "thigh": [0.082, 0.06] } },
  "weights": { "kind": "heat", "smooth": 2, "count": 4 },
  "limits":  { "shin": { "lock": [false, true, true], "min": [-3, null, null], "max": [150, null, null] } },
  "rules":   [ { "bone": "shin.L", "type": "ik", "chain": 2, "target": "foot_goal.L", "pole": "knee_goal.L", "pole_angle": -90 } ],
  "moves":   { "nod": { "keys": { "hips": [ { "f": 1, "at": [0, 0.96, 0] }, { "f": 12, "at": [0, 0.8, 0], "turn": [20, 0, 0] } ] } } } }
```

동작마다 규칙을 더하거나(`"rules"`), 규칙의 세기를 키로 주거나(`"influence": [[86, 1], [100, 0]]`), IK와 FK를 바꿀 수 있습니다(`"switch": [{ "bone": "forearm.R", "f": 86, "to": "fk" }]`). 바뀌는 프레임에서 뼈가 튀지 않습니다.

`"from": "hero.glb"` 이면 그 캐릭터의 뼈·메시·웨이트 위에 이어서 씁니다. 전체 키는 `rig/sheet.gd` 머리말에 있습니다.

### 파일

| 파일 | 하는 일 |
|---|---|
| `armature.gd` | 뼈: `add extrude subdivide symmetrize set_parent set_roll roll_to remove rename check` |
| `weights.gd`, `mesh.gd`, `bind.gd`, `skin.gd` | 웨이트 (`heat`, `envelope`, `normalize smooth mirror limit clean`), `Skeleton3D` + 스킨 메시로 묶기, 메시가 없을 때 뼈에 두르는 몸 |
| `fcurve.gd`, `fmodifier.gd`, `action.gd` | 커브 (보간 13가지 × 이징 3가지, 핸들 5가지, 바깥 구간 2가지), 모디파이어 8가지, 뼈 채널로 묶은 동작 |
| `constraints.gd`, `frames.gd`, `euler.gd` | 컨스트레인트 24가지, 공간 5가지, 세기(influence)와 순서 |
| `ik.gd`, `spline_ik.gd` | IK (체인 길이, 폴, 축마다 제한·잠금·뻣뻣함, 늘어나기, 회전 목표), 경로를 따라가는 체인 |
| `pose_tools.gd` | `copy paste(flipped) breakdown relax push reset`, FK ↔ IK 전환 (`fk_to_ik ik_to_fk switch`) |
| `nla.gd` | 트랙과 스트립 (배속, 반복, 거꾸로, 섞여 들어오고 나가기, 세기 커브), Replace Combine Add Subtract Multiply, `Animation` 으로 굽기 |
| `import.gd`, `humanoid.gd`, `take.gd`, `export.gd` | GLB·FBX 읽기, 어느 뼈가 무엇인지 (이름과 모양으로), motion3 테이크를 그 몸에 입히기, GLB 쓰기 |
| `sheet.gd`, `measure.gd`, `cli.gd` | 위의 시트, 동작을 재는 숫자, `clay.sh rig` |

### Blender 5.2와 견준 결과

`bash tests/rig/run.sh` 가 Blender를 뒤에서 돌려 같은 입력의 답을 받고, 여기 답과 견줍니다. 한계는 위치 0.1 mm, 각도 0.01도입니다.

| | 결과 | 가장 큰 차이 |
|---|---|---|
| 뼈 만들기, 롤, 대칭 | 같음 | 0.01도 안 (똑바로 앞을 보는 뼈만 0.025도, 까닭은 `test_armature.gd` 에) |
| 자동 웨이트와 스킨 | 같음 | 웨이트 0.004, 스킨 0.001 mm |
| 커브: 보간, 핸들, 바깥 구간, 모디파이어 | 같음 | 값 범위의 1e-5 |
| 컨스트레인트 24가지 (세기 1과 0.37, 넷을 쌓은 것) | 같음 | 0.0023 mm, 0.0001도 |
| IK: 제한 없는 체인, 폴, 세기, 경로 | 같음 | 한계 안 |
| 포즈 복사·뒤집기·사이 포즈 | 같음 | 0.0002 mm |
| NLA 74가지 쌓기 | 같음 | 한계 안 |
| GLB로 내보낸 캐릭터 16개를 Blender가 읽음 | 같음 | 키의 4e-6 |

**알려진 차이** (고치지 않고 받아들인 것):

- 노이즈 모디파이어는 모양만 비슷합니다. 난수가 다릅니다.
- 한쪽 핸들만 `auto_clamped` 이고 다른 쪽은 다른 종류인 키가, 키 셋이 만나는 곳에 있으면 커브가 조금 다릅니다.
- 축마다 다른 크기를 가진 뼈 아래에 돌아간 뼈가 있으면 축이 서로 직각이 아니게 됩니다. 그런 뼈에 `copy_rotation copy_transforms limit_rotation locked_track stretch_to child_of transformation pivot shrinkwrap action` 을 걸면 Blender와 최대 28 cm, 18도까지 다릅니다. 이때 코드가 종류마다 한 번씩 경고합니다. 크기를 세 축 똑같이 주면 생기지 않습니다.
- 제한·뻣뻣함·늘어나기·회전 목표가 있는 IK는 끝이 Blender만큼 목표에 가깝지만(1 mm 안), 가운데 관절의 자리는 다를 수 있습니다.
- 세 축이 모두 제한된 체인은 목표에 가는 길이 여럿이라 40개 가운데 1개가 Blender보다 8.8 mm 덜 닿습니다. 규칙에 `"again": true` 를 주면 한 번 더 찾아 이 차이가 없어지지만, 목표가 움직일 때 관절이 튈 수 있어 포즈 한 장에만 권합니다. 재생할 때는 앞 프레임에서 이어서 풉니다. 목표가 한 프레임에 1 cm씩 움직일 때 관절이 5 cm 넘게 튄 것은 472걸음 가운데 2번(최대 68 mm), Blender는 1번(최대 282 mm)입니다. 보통의 다리와 팔은 최대 10 mm입니다.

## 무대 (CozyClay 3.3.10의 물건, 조명, 오려내기)

`addons/godot_clay/stage/` 는 CozyClay 장면 파일 속의 **물건, 전등, 글자, 조형물, 오려낸 그림, 조명 룩**을 읽어서 Godot에 그대로 세웁니다. 물건을 놓고 고치고 묶고 복사하는 명령, 무엇이 무엇을 가리고 어디에 얹혀 있는지 재는 계산, 그림에서 배경을 지우는 계산도 있습니다.
위의 "CozyClay 룩"(`look/clay_look.gd apply_stage`)은 3.2.2의 조명이고 우리 샷이 쓰던 그대로 둡니다. 3.3.10 장면 파일은 여기 것(`stage/build/stage_set.gd`)으로 그립니다.

### 장면 파일 하나 그리기

```bash
bash addons/godot_clay/bin/clay.sh stage --scene shots/yard.json --out out/yard.png        # 그림 한 장 (그래픽 카드가 필요함)
bash addons/godot_clay/bin/clay.sh stage --scene shots/yard.json --do shots/do.json         # 명령으로 고치고 도로 적기 (그림 없음)
```

읽는 파일: CozyClay의 장면 문서(버전 1~5), `.cclayproject`(안에 든 그림·모델·HDR까지), 또는 `{objects, stage, camera, files}` 하나. 명령 파일은 목록입니다:

```json
[{"do": "object.add", "args": {"kind": "cube", "name": "Crate", "placement": {"x": -1.5, "z": 2, "rot": 20}}},
 {"do": "object.set", "args": {"id": "cube", "set": {"color": "#2a7f62", "scale": 0.5}}},
 {"do": "stage.applyLighting", "args": {"preset": "golden"}}]
```

명령: `object.add` `set` `update` `sculpt` `remove` `rename` `group` `ungroup` `groupUnderEmpty` `duplicate` `attach` `detach` `createKit`(방망이, 공, 칼, 권총, 담배, 라이터), `objects.arrange`, `objects.replace`, `asset.import`, `sculpt.compare`, `stage.set` `setKeyLight` `setEnvironment` `setStyle` `setFilmback` `applyLighting`.
그림이나 모델 파일은 `{"do": "asset.import", "args": {"file": "chair.glb", "placeAs": "mesh"}}` 로 들입니다(`cutout` 은 세운 그림, `backdrop` 은 뒤 배경). 파일은 장면 옆에, 프로젝트 파일이면 그 안에 들어갑니다. 인터넷에서는 아무것도 받지 않습니다. 조형물을 그림과 견주는 `sculpt.compare` 도 `"reference": {"file": "jug.png"}` 을 받습니다.
여러 개를 서로에 맞춰 놓을 때는 `objects.arrange` 가 편합니다. "탁자 왼쪽 20 cm", "선반 위", "둘 사이", "문을 바라보게"처럼 말하고, 뒤의 단계는 앞에서 만든 것을 이름으로 부릅니다. 겹친 것과 같은 면에 놓인 것을 대답에 적어 줍니다:

```json
{"do": "objects.arrange", "args": {"ops": [
  {"op": "create", "source": {"kind": "cube"}, "name": "Table", "position": {"world": {"x": 0, "y": 0, "z": 0}}},
  {"op": "create", "source": {"kind": "cylinder"}, "name": "Stool", "scale": {"x": 0.4, "y": 0.5, "z": 0.4}, "facing": {"towardId": "Table"},
   "position": {"relativeTo": "Table", "basis": "world", "side": "left", "gapM": 0.2, "support": "floor"}}]}}
```
대답과 경고와 거절은 원본의 말 그대로입니다. 하나라도 거절되면 거기서 멈추고 파일은 그대로입니다(끝 코드 2). 모르는 필드와 사람은 건드리지 않고 남깁니다.
다른 옵션: `--at 0,24` 프레임, `--camera` 카메라 블록, `--size`, `--finish toon`, `--theme`, `--save` 고친 장면을 적을 곳(`none` 이면 안 적음), `--json` 리포트를 적을 곳. `clay.sh --help` 에 모두 있습니다.

### 코드에서

```gdscript
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")
const StageSet := preload("res://addons/godot_clay/stage/build/stage_set.gd")

var file := SceneFile.read("res://shots/yard.json")
var things: Array = file.scene.objects
var nodes := Nodes.build(root, things, file.files)          # 물건
var lamps := Lights.build(root, things, nodes)              # 전등과 빛나는 물건
StageSet.build(root, file.scene.stage, {"maps": file.files})  # 해, 하늘, 안개, 바닥, 맞닿은 곳의 그늘
Nodes.place(nodes, things, frame, file.take); Lights.place(lamps, things, frame, file.take)
```

모든 값은 프레임 번호만으로 정해집니다. 아무 프레임이나 어떤 순서로 물어도 같습니다.

| 하고 싶은 것 | 파일 |
|---|---|
| 기록 만들기, 고치기, 묶기, 바닥에 내려놓기 | `things.gd`, `copies.gd`, `travel.gd`(길과 키), `attach.gd`(손에 든 것), `recipe.gd`(조형물) |
| 명령 한 줄로 | `commands.gd run(scene, id, args, actor)`, 받는 인자는 `data/command_schemas.json` |
| 서로에 맞춰 놓기 | `arrange.gd` |
| 파일 들이기, 만들어 둔 소품 | `bring_in.gd`, `kits.gd` |
| 누가 누구를 가리나, 무엇 위에 있나, 서로 파고드나, 화면에 얼마나 보이나 | `facts.gd`, `solid.gd` |
| 어느 전등이 얼굴에 얼마나 닿나, 너무 어둡지 않나 | `light_facts.gd`, `light_blockers.gd` |
| 조형물을 그림과 견주기, 깎아내기, 한 조각만 옮기기, 한 줄 요약 | `look/sculpt_compare.gd`, `sculpt_cut.gd`, `sculpt_part_edit.gd`, `sculpt_report.gd` |
| 사진에서 배경 지우기 | `matte.gd cut_out(img, options)`, 손질은 `matte_edit.gd` |
| 만화 같은 마감 (두 단계 명암, 검은 선) | `StageSet.build` 다음에 `build/finish.gd dress(root)` |

### 원본과 대조한 결과

`tests/stage/` 가 원본 코드를 Node에서 돌리고 같은 입력을 여기서 계산해 견줍니다. `bash tests/stage/run.sh` (이름을 주면 그것만). `run_all.sh` 는 짧은 것만 돌리고 `CLAY_STAGE=all` 이면 전부 돌립니다.

| 이름 | 견준 것 | 결과 (가장 큰 차이) |
|---|---|---|
| `things` `recipe` | 물건 기록과 조형물 만들기, 고치기, 묶기, 바닥에 놓기, 옛 파일 열기, 거절 6,284가지 | 모두 같음 (소수점까지) |
| `travel` | 길, 키프레임, 부모 사슬, 손에 든 것, 효과 4,112가지 | 자리 2.2e-6 m, 각도 1.4e-5° |
| `words` | 글자 54가지의 꼭짓점과 방향 | 5.0e-8 m, 5.1e-6 |
| `nodes` | Godot에 세운 모양 6, 카드 8, 모델 파일 19, 조형물 30, 장면 40개의 꼭짓점과 자리 | 자리 2.4e-7 m, 면의 방향 1e-4, 색 0.004 (0~1) |
| `lights` | 전등 60개 × 100프레임, 빛나는 물건 60개, 켤 전등 고르기, 막힌 전등, 그림자 상자 | 5e-15, Godot 노드에 넣은 값 6e-8 |
| `look` | 조명 룩 700가지, 하늘, 코드로 만든 HDR 셋, `.hdr` 파일 12개, 색 곡선 | 룩과 HDR 셋 같음, `.hdr` 화소 0.14 % |
| `coplanar` | 같은 면을 나눠 쓰는 물건 400장면에서 누가 앞인가 | 모두 같음 |
| `facts` `exposure` | 가림, 얹힘, 파고듦, 화면 속 크기, 얼굴에 닿는 빛, 어두움. 만든 장면 60개와 40개 | 판정은 모두 같음, 재어 낸 값 3.2e-7 m |
| `cut` `shape` | 조형물 깎기 67조각, 요약, 그림과 견준 점수 | 부피 0.014 %, 표면 0.00025 mm (8,040번 재서 14번은 1 mm 넘게 다름), 요약과 점수 같음 |
| `matte` | 배경 지우기 60장, 손질 336단계 | 화소까지 모두 같음 |
| `arrange` | 서로에 맞춰 놓는 목록 800개(200장면). 대답, 경고, 거절, 남은 장면 | 모두 같음 (4e-16) |
| `commands` `files` `import` `score` | 명령 1,320번(110장면), 장면 파일 160개, 파일 들이기 91번, 조형물 견주기 40번. 대답, 거절, 남은 장면 | 모두 같음 (자리 1.5e-7 m) |

그림은 원본의 three.js를 이 컴퓨터의 크롬(창 없이, 인터넷 없이)에서 돌려 얻은 30장면과 나란히 놓고 견줬습니다(`tests/stage/draw/`). "많이 다른 점"은 0~255 밝기가 16보다 더 다른 점입니다.

| 장면 | 평균 차이 (0~255) | 많이 다른 점 (%) |
|---|---|---|
| 물건, 낮 / 밤 / 스튜디오 | 0.79 / 0.46 / 0.27 | 0.76 / 0.29 / 0.34 |
| 섞은 장면, 낮 / 해 질 녘 / 스튜디오 | 0.94 / 0.21 / 0.19 | 1.57 / 0.04 / 0.28 |
| 해, 스폿, 전구, 촛불, 원뿔, 벽 세 장 | 0.22, 0.05, 0.05, 0.06, 0.10, 0.15 | 0.13 이하 |
| HDR 벌판 / 소프트박스 / 거리 | 0.66 / 0.23 / 0.74 | 0.51 / 0.46 / 0.15 |
| 맞닿은 곳의 그늘 (세기 0, 0.3, 1, 넓게) | 1.21, 1.19, 1.17, 0.92 | 1.44, 1.42, 1.35, 0.17 |
| 같은 면에 놓인 물건들 / 닿는 거리가 정해진 전등 | 0.76 / 0.03 | 0.45 / 0 |
| 유리 모델 파일 | 0.83 | 0.68 |
| 글자 | 0.35 | 0.62 |
| 만화 마감 (다섯 장면) | 0.26 ~ 1.01 | 0.75 ~ 2.15 |

많이 다른 점의 95 %는 물건의 가장자리에 있습니다.

### 원본과 다른 것

- **전등 밝기**: 원본의 cd를 Godot에 `세기 / π` 로 넣습니다(해가 아닌 전등은 원본이 그러듯 ×0.35 먼저). 1, 2, 4 m 앞 벽의 밝기가 0.15 안에서 같습니다. 10 cm보다 가까운 벽만 다릅니다. 전등은 원본처럼 16개까지, 그림자는 넷까지이고 넘친 것은 이름을 알려 줍니다.
- **해 그림자**: Godot은 그림자 상자를 직접 정할 수 없어서 가장자리의 부드러움이 조금 다릅니다.
- **맞닿은 곳의 그늘**은 같은 식이지만 깊이를 따로 그리지 않고 그림의 표본에서 되살립니다. 깊이는 99.5 %의 점에서 5 mm 안에서 같습니다.
- **같은 면에 놓인 물건**은 이긴 쪽의 그 면만 앞으로 당깁니다(원본은 물건 전체).
- **겹친 투명한 것** 여러 장, 그 가장자리와 안개는 어림입니다. 유리 뒤의 오려낸 그림은 유리 너머로 보이지 않습니다.
- **글자**: 라틴 글자·숫자는 원본의 서체(Helvetiker Bold)로 점 하나까지 같습니다. 한글처럼 그 서체에 없는 글자는 시스템 글꼴(맑은 고딕 등)로 평평하게 씁니다. 원본은 그림을 카드에 붙이고 여기는 그 윤곽의 얇은 면이라, 카드 밖으로 나가는 `Ü` 의 점이 원본에서는 잘리고 여기서는 보입니다. 다른 글꼴은 `words_node.gd` 의 `flat_font`.
- **깎아내기**는 Godot의 CSG(Manifold)를 씁니다. three-bvh-csg가 틈을 남기는 다섯 경우(67 중)에는 틈 없는 쪽의 부피가 맞는지 따로 세어 확인했습니다.
- **모델 파일**: Draco와 meshopt로 눌린 GLB는 Godot이 실행 중에 못 풀어서 회색 상자가 됩니다. 스킨이 있는 모델의 가림은 처음 자세로 잽니다. 유리(`KHR_materials_transmission`)는 비치는 정도, 굴절, 두께만 읽고 그 그림과 색 흡수는 읽지 않습니다. 2048 픽셀이 넘는 그림은 Godot의 필터로 줄입니다.
- **만화 마감**에서 캡슐의 코팅에 비친 하늘은 끕니다. 손으로 그은 선(marks)은 없습니다.
- 이름 비교의 글자 정규화 표는 유니코드 15.1입니다(Node는 17.0).
- 반지름 있는 온몸 둘이 겹치는 깊이를 물으면 원본은 "Maximum call stack size exceeded" 로 죽습니다. 여기는 답합니다.

### 옮기지 않은 것

| 원본 | 까닭 |
|---|---|
| `objects.batch`, 만들어 둔 카드(`made-…`), 되돌리기와 명령 버스 | AI 대화창과 편집기의 일 (5단계) |
| 사람, 옛 문서(버전 3 이하)의 프레임을 초당 20에서 24로 옮기기 | 5단계. 파일에는 그대로 남음 |
| 전구와 원뿔 표시, 손잡이, 오려내기 화면(`object.matte`) | 편집기 화면. 계산은 옮김 |
| OBJ 옆의 MTL과 그 그림 | 원본도 읽지 않음 |
| GIF 그림 | Godot이 읽지 못함 |

## 샷과 내보내기 (CozyClay 3.3.10의 샷, 컷, 내보내기)

영화 한 편을 샷 목록으로 다루고, 다른 프로그램이나 영상 AI에 넘길 글과 그림을 만듭니다. `addons/godot_clay/shots/` 가 샷과 카메라, `addons/godot_clay/export/` 가 내보내기입니다.

```gdscript
const Document := preload("res://addons/godot_clay/shots/document.gd")
const Commands := preload("res://addons/godot_clay/shots/commands.gd")
const Otio := preload("res://addons/godot_clay/export/otio.gd")
var doc: Dictionary = Document.read(FileAccess.get_file_as_string("res://shots.json"))   # CozyClay가 저장한 1~7판 문서도 읽음
var got: Dictionary = Commands.run("shot.frame", state, {"subjectIds": ["anna"], "framing": {"intent": {"size": "medium shot", "level": "eye", "view": "front", "side": "left"}}})
# got.state: 고친 상태, got.checks: 가려짐과 잘림, got.error / got.code: 거절한 까닭
var cuts: Variant = Otio.text(scene, doc.shots)                                          # 편집 프로그램이 읽는 컷 목록
```

`shot.frame` 은 말로 적은 구도에서 카메라를 구합니다. `"over": "shot"` 은 테이크 내내 다 보이는 한 자리를, `"over": "travel"` 은 인물을 따라가는 레일을 찾습니다. 명령 목록은 `commands.gd` 의 `LIST`, 상태(`state`)에 넣을 것은 `shots/framing.gd` 맨 위에 있습니다. 같은 장면에서 여러 번 물을 때는 상태에 `"kept": {}` 를 하나 넣어 두면 인물의 모션을 다시 계산하지 않습니다 (인물, 테이크, 물건이 바뀌면 새로 계산합니다).

| 파일 | 하는 일 |
|---|---|
| `shots/document.gd`, `block.gd`, `cuts.gd` | 샷 문서, 샷의 카메라, 자르기·붙이기·옮기기 |
| `shots/sample.gd`, `direction.gd`, `follow.gd`, `rail_head.gd`, `move.gd`, `lens.gd` | 프레임마다의 카메라: 키, 팔로우, 레일, 크레인, 겨냥, 렌즈 |
| `shots/framing.gd`, `words.gd`, `travel.gd`, `commands.gd` | 말로 적은 구도, 가려짐, 테이크 전체를 담는 카메라, 샷 명령 |
| `export/otio.gd`, `usd_camera.gd` | 컷 목록, USD 카메라 |
| `export/shot_meta.gd`, `prompt.gd`, `reference.gd` | 샷 설명, 영상 AI에 줄 프롬프트, 장면 사실 |
| `export/names.gd`, `zip.gd`, `sizes.gd`, `storyboard.gd`, `slate.gd`, `plan.gd`, `closeup.gd`, `pack.gd` | 파일 이름, 압축, 그림 크기, 스토리보드, 화면 글씨, 배치도, 가까이 보기, 샷 묶음 |
| `export/pixels.gd`, `pixels_gpu.gd`, `depth_plate.gd` | 줄이기, 모자이크, 흐림, 깊이 영상의 밝기 (그래픽 카드로 하는 것은 `pixels_gpu.gd`) |

샷과 내보내기에는 명령줄 명령이 없습니다. 위 예처럼 GDScript에서 부릅니다. 컷 목록, USD 카메라, 프롬프트, 압축 파일은 다 된 글과 파일로 나옵니다. 스토리보드, 화면 글씨, 배치도, 가까이 보기는 무엇을 어디에 그릴지의 목록까지, 깊이 영상은 점마다의 밝기까지 계산합니다. **그것을 그림이나 영상 파일로 저장하는 부분은 아직 없습니다.**

### 샷과 내보내기를 원본과 대조한 결과

`tests/export/` 이 CozyClay 3.3.10의 원본 코드를 Node에서 돌리고, 같은 입력을 여기서 계산해 견줍니다. 글로 나오는 것(문서, 컷 목록, USD, 프롬프트, 압축 파일)은 한 글자, 한 바이트까지 같아야 하고, 위치는 1e-4 m, 각도는 0.01°까지입니다.

```bash
bash tests/export/run.sh                      # 그림을 안 그리는 것 전부
CLAY_PART=2/3 bash tests/export/run.sh travel # 오래 걸리는 travel은 나눠서
bash tests/export/run.sh pixels_gpu           # 그래픽 카드가 필요한 것은 이름을 불러야 돌아감
```

| 세트 | 무엇을 | 경우 | 가장 큰 차이 |
|---|---|---|---|
| `shots` | 샷 문서(1~7판, 망가진 것 포함), 카메라 블록, 자르기·붙이기·옮기기, 렌즈, 시간 표시 | 19038 | 글자까지 같음 |
| `camera` | 샷 카메라의 모든 프레임: 키, 팔로우, 레일, 크레인, 겨냥, 몸을 화면에 붙들기 | 43649 | 0.0018 mm / 0.0000002° |
| `framing` | 말로 적은 구도에서 카메라 구하기, 가려짐과 잘림, 샷 명령 28가지와 거절 | 11180 | 숫자와 글이 같음 |
| `travel` | 테이크 내내 한 자리에 선 카메라, 인물을 따라가는 레일 | 장면 22, 물음 242 | 자리 0.01 mm, 각도 0.0006°, 화면을 채우는 비율은 제 크기의 백만분의 4.4. 레일의 빠르기 곡선은 0.0008 |
| `formats` | OTIO 컷 목록, USD 카메라, 숫자 쓰기 | 10513 | 글자까지 같음 |
| `prompt` | 샷 프롬프트, 영화 전체 설명, 장면 사실 | 3114 | 글자까지 같음 |
| `sheets` | 파일 이름, 압축 파일, 스토리보드, 배치도, 가까이 보기, 화면 글씨 | 24818 | 바이트까지 같음 |
| `pixels` | 줄이기, 이어 붙이기, 모자이크, 흐림, 부드러운 가장자리, 깊이 영상의 밝기 | 1140 | 바이트까지 같음 |
| `pixels_gpu` | 같은 그림을 그래픽 카드로 | 124 | 1,724,240바이트 중 20바이트가 밝기 한 단계, 깊이는 251,507 중 1 |

원본의 걷기는 자리를 백만분의 1 m만 옮겨도 발걸음이 달라질 때가 있습니다 (손이나 발이 1 m 가까이 다른 곳에 놓입니다). 그래서 `travel` 은 여기서 만든 테이크가 원본과 같으면 (관절 좌표의 만분의 1 안에서: 원점에서 5 m 떨어진 곳이면 0.5 mm) 그것을, 아니면 원본의 테이크를 받아서 카메라만 견줍니다. 레일의 빠르기 곡선(`envelopes`)도 멈추기 직전에는 원본 스스로 흔들립니다. 인물을 몇 µm 옮겨 원본이 흔들리는 폭을 재고, 그 폭(많아야 1.5배) 안인지 봅니다.

### 샷과 내보내기에서 원본과 다르게 한 것

| 자리 | 여기서는 |
|---|---|
| 팔로우 카메라의 반응이 프레임보다 빠를 때 | 원본은 카메라가 튀어 나갑니다. 여기서는 스프링을 프레임이 따라갈 수 있는 데(0.82 / 프레임 시간)까지만 빠르게 합니다 |
| `followCam` 이 목록이나 글자로 저장된 문서 | 그 값을 버리고 기본값을 씁니다 |
| 프레임 번호가 없는 레일 구간 | 구간이 없는 것으로 봅니다 |
| 레일 구간보다 짧은 샷 | 구간을 그대로 둡니다. 원본은 그런 샷이 하나라도 있으면 목록을 저장하지 않습니다 |
| 명령의 인수가 틀렸을 때 | 거절하는 까닭의 분류(`code`)는 같고 문장은 다릅니다 |
| 글자 수에 맞춰 자르다가 이모지 한가운데가 걸릴 때 | 이모지를 뺍니다. 원본은 깨진 반쪽을 남깁니다 |
| 그래픽 카드로 하는 흐림, 부드러운 가장자리, 깊이 영상 | 밝기 256단계 중 한 단계까지 다를 수 있습니다 |
| 샷의 초점(`focusTake`), 영화의 `rate`, `standing`, 테이크의 `shown`, 인물의 `body` | 여기서 더한 것입니다. 쓰지 않으면 나오는 글이 원본과 같습니다 |
| 대화창의 AI에게 장면 설명을 써 달라고 하는 부분, 카메라 트랙 캐시 | 없습니다 |

## 테스트

```bash
bash tests/run_all.sh            # 전부 (창 테스트 포함, Godot을 한 번에 하나씩 띄움)
bash tests/run_all.sh --no-gpu   # 창 없이 되는 것만
bash tests/parity.sh             # CozyClay 대조만
```

| 테스트 | 확인하는 것 |
|---|---|
| `tests/parity.sh` | GDScript 수학을 CozyClay 원본(Node에서 직접 import)과 같은 입력으로 돌려 비교. 한계 1e-4. `cozyclay` npm 패키지가 필요합니다 (`npm install -g cozyclay` 또는 `COZYCLAY=<패키지 폴더>`) |
| `tests/test_rig.gd` | 떼어 낸 엔진이 godot_cartoon의 원래 엔진과 비트 단위로 같은지 (`tests/golden/`), 임의 접근 == 순서 재생, `subject_fn` 응답 형태, 노드 기록 방식, AnimationPlayer 장면, 파일 저장 |
| CLI | 데모 장면의 `info` 리포트 값, 스틸 PNG, 한 프레임만 뽑은 스틸 == 여러 장 사이에서 뽑은 같은 프레임 (바이트 동일) |
| 툴 | 화면 밖 창에서 실제 키·마우스 이벤트로 조작하는 시나리오 `demo`, `follow`, `smoke` |
| `tests/test_look.gd` | 룩의 값을 CozyClay 원본과 비교: 무늬 타일 10종(바이트 동일), 재질 표, 색, 자동 색, 조명 프리셋 8종 × 테마의 계산 결과와 환경 맵 |
| `tests/effects_parity.mjs`, `tests/sculpt_parity.mjs` | 효과의 입자와 조형물의 메시를 CozyClay 원본이 만든 것과 비교. three 0.187이 `out/npm` 에 있어야 합니다 (없으면 건너뜀) |
| `tests/test_motion.gd` | 모션: 아무 순서로 뽑은 프레임 == 순서대로 재생한 프레임 (뼈 65개 × 471프레임, 비트 단위), 디딘 발이 1 mm 안에 머무는지, NaN·다리 길이, 앉은 자리, 상자 위의 손, 카메라용 `subject` 가 순수 함수인지. 그리고 모션 데모의 `info` 와 스틸 (한 프레임만 뽑은 것 == 여럿 사이에서 뽑은 것) |
| `tests/motion3/test_life.gd` | 살아 있는 몸: 가만히 있어야 할 것이 가만히 있고 움직여야 할 것이 움직이는지 |
| `tests/motion3/run.sh` | 모션 3을 CozyClay 3.3.10 원본과 비교 (위 "원본과 대조한 결과"). `run_all.sh` 는 짧은 것만 돌리고, `CLAY_MOTION3=all` 이면 전부 돌립니다 (15분 넘게 걸림) |
| `tests/export/run.sh` | 샷과 내보내기를 CozyClay 3.3.10 원본과 비교 (위 "샷과 내보내기를 원본과 대조한 결과"). `run_all.sh` 는 `CLAY_EXPORT="shots formats"` 처럼 이름을 주면 그것만, `all` 이면 그림을 안 그리는 것을 모두 돌립니다 |
| `bash tests/rig/run.sh [armature weights curves constraints ik posing layers import command]` | 리깅: Blender 5.2가 만든 값과 비교. `.clay.env` 의 `BLENDER` 가 필요합니다. `run_all.sh` 에는 들어 있지 않습니다 (전부 약 5분) |
| 룩 스틸 | `--look` 스틸, 룩 데모 스틸. `out/look_compare/cozyclay/` 에 CozyClay 프레임이 있으면 같은 장면을 그려 픽셀 비교 (없으면 건너뜀) |

`tests/test_motion.gd` 는 `bash tools/fetch_anims.sh` 로 받은 클립(`assets_src/anim`)이 있어야 모두 통과합니다. 없으면 손 자세 하나("left wrist")가 틀려서 `FAILS=1` 로 끝납니다.

`CLAY_SHEETS=<JSON 폴더>` 를 주면 실제 시트들에 블록을 넣었다 빼서 원래 바이트로 돌아오는지도 확인합니다.

## 한계

여기 적은 것은 카메라 블록(`cam_rig.gd`, `clay.sh info`·`stills`)의 한계입니다. 다른 부분의 한계는 각 장에 있습니다: "룩에서 같지 않은 것", "모션의 한계", 그리고 모션 3, 무대, 샷과 내보내기 장의 "옮기지 않은 것"과 원본과 다른 점.

- **벽을 피하지 않습니다.** 팔로우·레일 카메라는 벽이나 기둥을 그냥 지나갑니다. 충돌 검사도, 가림 검사도 없습니다. 리포트의 `in_frame` 도 화면 범위만 봅니다. 스틸로 확인하고 거리·방향을 손으로 고치세요.
- 렌즈 mm는 16:9 기준입니다 (세로 게이트 20.25 mm). 다른 화면비로 뽑아도 세로 화각은 그대로이고 가로만 달라집니다.
- 피사계 심도, 초점, 노출은 다루지 않습니다. 위치·방향·렌즈·기울기만 정합니다.
- 인물은 발 위치와 눈 높이 하나로만 압니다. 팔다리나 몸통 크기는 모릅니다. 샷 크기 이름("클로즈업" 등)은 키 1.8 m를 가정한 값입니다.
- 물리나 `_process` 로만 움직이는 장면은 임의 프레임으로 갈 수 없어서 결정적이지 않습니다. `clay_apply(f)` 를 구현해야 합니다.
- 노드 기록 방식(`clay_subject` 없음)은 범위의 모든 프레임을 한 번 재생하므로 무거운 장면에서는 느립니다.
- 카메라 블록은 카메라 한 대의 프레임별 구도만 만듭니다. 화면 전환과 여러 카메라 동시 사용은 없습니다. 컷은 "샷과 내보내기"가 맡습니다.
- CozyClay의 카메라 기능 중 카메라 블록으로 옮긴 것은 무브 보간·팔로우·레일·속도 곡선·무브 분류입니다.
- 툴 화면은 한국어입니다.
- MCP 서버는 없습니다. 에이전트는 `clay.sh` 를 씁니다.
- 상시 장면 편집 창(`bash addons/godot_clay/bin/clay.sh edit --scene shot.json`)은 파일이 바뀔 때마다 장면을 바로 다시 읽고, 클릭 선택·이동(`W`)·회전(`E`)·크기(`R`)·오류 부위 표시(`M`, 프레임·관절·시점·대상 ID 기록)·선택 대상 고정 요청·자동 저장·실행 취소(`Ctrl+Z`/`Ctrl+Y`) 및 재시작 복구(`<scene>.clay_edit.json`)를 지원합니다. 실행 취소는 그 편집만 되돌리고, 그 뒤에 다른 프로그램이 파일에 쓴 것은 남깁니다. 글 요청은 정해진 말(크기, 이동, 회전, 색, 옆에 놓기)만 알아듣고 모르는 말은 거절합니다. 창 없이 세션 작업만 실행할 때는 `--op status|undo|redo|<op.json>` 을 씁니다.
- Windows + Git Bash, Direct3D 12에서만 확인했습니다. Linux와 Vulkan은 확인하지 못했습니다.

## 라이선스와 출처

**AGPL-3.0-or-later** 입니다. 전문은 `LICENSE`.

카메라 수학과 블록 모델은 CozyClay 3.2.2 (AGPL-3.0-or-later)의 아래 파일을 GDScript로 옮긴 것이고, 옮긴 파일마다 머리말에 출처를 적어 두었습니다.

| CozyClay 원본 | 여기 |
|---|---|
| `src/camera-move.js`, `src/shot.js`, `src/monotone-cubic.js`, `src/speed-envelope.js` | `addons/godot_clay/cam_math.gd` |
| `src/camera-follow.js` | `addons/godot_clay/cam_follow.gd` |
| `src/camera-block.js`, `src/camera-direction.js` (블록 모델: keys / follow / rail) | `addons/godot_clay/cam_rig.gd` |
| A→B "달리 그립" 작업 방식 | `addons/godot_clay/tool/camtool.gd` |
| `src/material-presets.js`, `src/material-look.js`, `src/primitive-look.js`, `src/props.jsx`, `src/auto-color.js`, `src/auto-flat.js`, `src/room.jsx`, `src/stage-sky.jsx`, `src/stage-capture.jsx`, `src/grid-floor.jsx` | `addons/godot_clay/look/clay_look.gd`, `look/shaders/clay_*.gdshader` |
| `src/material-textures.js` | `addons/godot_clay/look/clay_patterns.gd` |
| `src/stage-lighting.js`, `src/stage-environment.js` | `addons/godot_clay/look/stage_look.gd` |
| `src/proxy-figure.jsx`, `src/stage-characters.jsx`, `src/poses.js`, `src/part-colours.js` | `addons/godot_clay/look/clay_figure.gd` |
| `src/sculpt-*.js` (geometry, shapes, loft, curve, detail, noise, recipe, colours, scatter) | `addons/godot_clay/look/clay_sculpt.gd`, `look/sculpt_*.gd` |
| `src/effects/` | `addons/godot_clay/look/clay_effects.gd`, `look/shaders/effect_*.gdshader` |

`motion3/` 은 CozyClay 3.3.10 (AGPL-3.0-or-later)의 `src/motion3`, `src/motion` 을 옮긴 것입니다. 파일별 짝은 "모션 3 › 원본과 여기"에 있습니다. 대조할 때 쓰는 원본(`cozyclay-3.3.10.tgz`)과 three.js 0.187(MIT)은 `tools/fetch_cozyclay_ref.sh`, `tools/fetch_three_ref.sh` 가 체크섬을 확인하고 `out/ref` 에 받으며, 저장소에는 넣지 않습니다.

룩 셰이더의 조명 모델과 DFG 표, 구워 넣은 방(`look/room_env.res`)은 three.js r187 (MIT)에서 온 것이고 해당 파일 머리말에 적어 두었습니다. 마네킹(Mixamo Y Bot / X Bot)은 Adobe Mixamo의 것이라 이 저장소에 넣지 않았습니다.

이 애드온을 넣어 배포하는 결과물에는 AGPL 조건이 따라갑니다 (소스 공개, 고친 버전을 네트워크 서비스로 제공할 때의 소스 제공 등). 정확한 조건은 `LICENSE` 를 보세요. 애드온 폴더만 복사해 갈 때는 `addons/godot_clay/LICENSE` 와 파일 머리말을 지우지 마세요.
