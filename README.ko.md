# Clay Director

Godot 4로 만드는 빠른 클레이 프리비즈. AI 에이전트가 쓰기 좋게 만들었습니다. &nbsp; [English](README.md) · **한국어**

> **아직 완성된 프로젝트가 아닙니다.** 앞으로 개발할 것이 많이 남아 있습니다. 남은 일은 [TODO.md](TODO.md)에 있습니다. 같이 만들어 주시면 좋겠습니다.

## 왜 공개하나

Godot은 AI가 이해하기 쉽습니다. 장면, 코드, 설정이 전부 글로 되어 있습니다. 작업도 빠릅니다. 몇 초 만에 켜지고, 창 없이 확인할 수 있고, 그림은 그래픽 카드가 실시간으로 그립니다.

그 위에 **빠른 클레이**를 만들려고 코드를 공개합니다. 여기서 클레이는 [CozyClay](https://github.com/HaD0Yun/CozyClay)가 하는 일을 말합니다. 단순한 인형과 세트, 조명, 카메라로 영상을 찍기 전에 장면을 미리 보는 것입니다. AI에게 장면을 말하면 AI가 짧은 글 파일을 쓰고, 단순한 장면이면 1분 안에 결과를 봅니다.

## CozyClay와 나란히 본 예시

왼쪽은 CozyClay의 그림을 그쪽 저장소와 패키지에서 그대로 불러온 것이고, 오른쪽은 그걸 보고 새로 만든 것입니다. 아직 만드는 중입니다.

| CozyClay | Clay Director |
|---|---|
| **밤의 트럭**<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/truck-greybox-poster.jpg" width="355" alt="CozyClay: 밤의 트럭"><br>원본을 시댄스(Seedance)로 바꾼 것:<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/truck-seedance-poster.jpg" width="355" alt="CozyClay: 밤의 트럭, Seedance"> | [demo/cozy/truck](demo/cozy/truck/film.gd)<br><img src="docs/img/cozy/truck.gif" width="355" alt="Clay Director: 밤의 트럭"> |
| **기둥 점프**<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/cozyclay-seedance-vs-greybox-poster.jpg" width="355" alt="CozyClay: 기둥 점프"> | [demo/cozy/pillar_jump](demo/cozy/pillar_jump/film.gd)<br><img src="docs/img/cozy/pillars.gif" width="355" alt="Clay Director: 기둥 점프"> |
| **징검돌**<br><img src="https://raw.githubusercontent.com/HaD0Yun/CozyClay/v3.3.10/docs/images/readme/scene-stones.gif" width="355" alt="CozyClay: 징검돌"> | [demo/cozy/stepping_stones](demo/cozy/stepping_stones/film.gd)<br><img src="docs/img/cozy/stones.gif" width="355" alt="Clay Director: 징검돌"> |
| **마을 광장**<br><img src="https://cdn.jsdelivr.net/npm/cozyclay@3.2.2/dist/media/step-shoot-poster.jpg" width="355" alt="CozyClay: 마을 광장"> | [demo/cozy/town_shoot](demo/cozy/town_shoot/film.gd), [town_stage](demo/cozy/town_stage/film.gd), [town_move](demo/cozy/town_move/film.gd)<br><img src="docs/img/cozy/town.gif" width="355" alt="Clay Director: 마을 광장"> |

CozyClay 그림에서 실사처럼 보이는 부분은 클레이 영상을 영상 AI(Seedance)에 넣어 뽑은 것입니다. 그 부분은 만들지 않았습니다.

## 할 수 있는 것

- **인형**: 서기, 걷기, 앉기, 손 뻗기, 물건 집어 나르기, 점프. 언제 어디로 가는지 적으면 엔진이 걸음을 계산하고, 미끄러지는 발, 꺾인 팔꿈치, 빗나간 손을 찾아 알려 줍니다.
- **머리카락과 옷**: 몸과 바람을 따라 흔들리고, 몸이나 바닥을 뚫지 않게 막습니다.
- **카메라**: 다가가기, 따라가기, 레일, 손에 든 흔들림, 렌즈 mm, 컷.
- **세트**: 나무, 집, 가게, 길, 물, 가로등, 연기, 점토 느낌과 만화 느낌.
- **리깅**: 뼈, 자동 웨이트, 컨스트레인트, IK, 레이어, GLB 읽기와 쓰기.
- **내보내기**: 샷 목록, 컷 목록(OTIO), USD 카메라, 깊이 영상, 영상 AI에 줄 참고 영상과 프롬프트.

![재질과 인형](docs/img/look.jpg)

걸린 시간입니다. GeForce RTX 3050 6 GB, Windows 10, Godot 4.7.2에서 명령 하나 전체를 쟀습니다.

| 일 | 첫 명령 | 그다음부터 |
|---|---|---|
| 카메라 구도를 숫자로 확인 (그림 없음) | 약 2초 | 0.6초 |
| 11초짜리 동작(앉았다 일어나기) 계산과 검사 | 약 9초 | 1초 |
| 트럭 예시의 동작 전부(30초, 두 사람) 계산, Rust 부분 사용 | 약 22초 | 8초 |
| 트럭 예시 다시 확인, 동작은 전에 계산한 것 | 약 16초 | 2초 |
| 그림 3장 (960x540) | 약 3초 | 0.7초 |
| 그림 240장 (1920x1080), 물건 20개가 있는 장면 | 약 9초 | 3.7초 |

**Godot은 켜진 채로 기다립니다.** 첫 명령 시간의 대부분은 스크립트를 읽는 시간입니다. 그래서 Godot이 뒤에서 켜진 채로 있고, 다음 명령은 바로 시작합니다. 명령은 그대로 쓰면 됩니다. 영상 파일을 고쳐도 다시 켜지지 않고, 엔진을 고치면 알아서 새로 켜집니다. 10분 동안 일이 없으면 스스로 꺼집니다. 메모리는 계산용이 약 0.2GB, 그림용이 0.6~0.9GB입니다.

- `.clay.env`에 `CLAY_STAY=0`: 명령마다 새로 켭니다. 다른 숫자를 적으면 그 초만큼 기다립니다.
- `bash addons/godot_clay/bin/stay.sh end`: 지금 바로 끕니다.

**PNG와 WebP.** 그림은 PNG로 저장합니다. `.clay.env`에 `CLAY_PICTURES=webp`를 적으면 WebP로 저장합니다. 둘 다 화질은 그대로입니다. 저장은 PNG가 빠릅니다. 1920x1080 240장이 PNG는 3.4초에 112MB, WebP는 4.9초에 74MB입니다.

**한 번 만든 모양은 저장해 둡니다.** 나무, 음식, 전구 같은 점토 모양은 처음 한 번만 계산해서 `.godot/clay_shapes`에 저장하고, 다음에 켠 Godot은 그 파일을 읽습니다. 마을 광장의 물건 182개를 만드는 데 처음에는 6.6초, 그다음부터는 약 1.4초 걸립니다. 모양이나 엔진 코드가 바뀌면 새로 계산합니다. 이 폴더는 언제든 지워도 되고, `CLAY_SHAPES=0`이면 저장하지 않습니다. `demo/cozy` 방식의 영상에서는 장면마다 움직일 수 있는 물건만 다시 놓습니다.

**동영상 압축은 그래픽카드가 합니다.** NVIDIA 카드가 있고 ffmpeg이 그 카드를 쓸 수 있으면 카드로, 아니면 CPU로 mp4를 만듭니다. 1920x1080 그림 222장을 압축하는 데 6.3초 걸리던 것이 2.6초로 줄었습니다. 화질은 거의 같지만 파일은 커집니다. 영상 두 개에서 1.5배와 1.8배였습니다. 작은 파일이 필요하면 `.clay.env`에 `CLAY_GPU=0`을 적습니다. AMD와 인텔 카드는 아직 쓰지 않습니다.

Blender와 나란히 재어 본 비교는 아직 없습니다. 사진 같은 최종 화질이 필요하면 Blender가 낫습니다.

## 시작하기

[Godot 4.4 이상](https://godotengine.org/download)(4.8에서 테스트했습니다: 검사 스크립트와 예시 영상 7개 전부)이 필요합니다. Windows는 Git Bash, mp4로 묶으려면 [ffmpeg](https://ffmpeg.org/)도 있어야 합니다.

```bash
git clone https://github.com/gyupro/godot-clay-director.git
cd godot-clay-director
cp clay.env.example .clay.env                   # 열어서 내 Godot 실행 파일 자리를 적습니다

bash demo/cozy/run.sh park check                # 숫자만, 그래픽 카드 없이
bash demo/cozy/run.sh park draw                 # 그림: out/cc/park/draw.png
bash demo/cozy/run.sh park film                 # 영상: out/cc/park/park.mp4
```

다른 예시: `stepping_stones`, `truck`, `pillar_jump`, `town_stage`, `town_move`, `town_shoot`.

**Rust 부분.** 제일 느린 계산(동작, 그리고 나무·덤불·바위의 울퉁불퉁한 찰흙 표면)은 Rust로도 만들어 두었습니다. 결과는 완전히 같고 더 빠릅니다.

- **Windows:** 따로 할 일이 없습니다. 빌드한 파일이 저장소에 들어 있습니다.
- **직접 빌드** (Linux, macOS, 또는 코드를 고쳤을 때): [Rust](https://rustup.rs/)를 깔고 `bash native/build.sh`를 돌립니다. Linux와 macOS는 아직 해 보지 않았습니다.
- **없어도** 전부 돌아갑니다. 느릴 뿐입니다. `CLAY_NATIVE=0`이면 쓰지 않습니다.

코드를 고칠 때 지키는 규칙은 [CODING.ko.md](CODING.ko.md)에 있습니다.

내 프로젝트에 넣으려면 `addons/godot_clay` 폴더만 복사하면 됩니다.

## AI에게 시키기

이 폴더에서 Claude Code 같은 에이전트를 켜고 말하면 됩니다.

> AGENTS.md와 demo/cozy/kit/README.md를 읽고, demo/cozy/park를 복사해서 아이가 어른에게 걸어가는 장면으로 바꿔 줘. 먼저 숫자로 확인하고 그다음에 그림을 보여 줘.

## 아직 안 되는 것

- 걷기는 쓸 만하지만 머리가 미끄러지듯 움직이고, 어깨가 거의 안 움직이고, 든 손이 가끔 얼어붙습니다.
- 인형만 있습니다. 얼굴 있는 사람은 없습니다.
- Windows와 Direct3D 12에서만 확인했습니다. Linux, macOS, Vulkan은 안 해 봤습니다.
- 아직 편집기가 없습니다. 물건을 손으로 선택해 옮기고, 선택한 것을 채팅으로 고치는 기능은 [TODO.md](TODO.md)에 있습니다. CozyClay에는 편집기가 있고 브라우저에서 돌아갑니다.
- 모든 일을 글 파일과 `clay.sh` 명령 하나로 합니다. Claude Code나 Codex처럼 명령을 실행할 수 있는 AI에는 MCP 서버가 필요 없습니다. 명령을 실행할 수 없는 채팅 앱에서는 아직 쓸 수 없습니다.
- 첫 명령은 그다음 명령보다 3~13초 더 걸립니다. Godot이 스크립트를 읽는 시간입니다.

전체 목록은 [TODO.md](TODO.md)에 있습니다.

## 목표

"이런 장면 찍어 줘"라고 하면 AI가 자연스러운 움직임으로 몇 분 안에 끝까지 만드는 것. 사람이 마우스를 잡지 않아도 되게.

## 같이 해요

[TODO.md](TODO.md)에서 하나 골라 이슈로 알려 주시고 풀 리퀘스트를 보내 주세요. AI에게 시켜도 됩니다. 결과는 직접 한 번 보고 보내 주세요. 몇 번째 프레임이 어색한지 알려 주시거나 다른 컴퓨터에서 돌려 보고 결과를 알려 주시는 것도 큰 도움이 됩니다.

## 문서

| | |
|---|---|
| [demo/cozy/kit/README.md](demo/cozy/kit/README.md) | 영상 하나를 쓰는 법 (영어) |
| [AGENTS.md](AGENTS.md) | AI 에이전트용: 일하는 순서, 예, 함정 (영어) |
| [docs/acting.md](docs/acting.md) | 코드로 쓰는 몸짓: 걷기, 보기, 손짓 (영어) |
| [docs/reference.md](docs/reference.md) | 모든 기능의 설명서 |

확인은 `bash tests/run_all.sh --no-gpu` 로 돌립니다. 원본과 견주는 항목에는 Node와 CozyClay가 필요합니다.

## 라이선스

[AGPL-3.0-or-later](LICENSE). [CozyClay](https://github.com/HaD0Yun/CozyClay)(AGPL-3.0-or-later)에서 옮긴 코드가 들어 있어서 같은 라이선스를 씁니다. 보내 주시는 코드도 같은 라이선스가 됩니다. 그 밖에 가져다 쓴 것은 [THIRD_PARTY.md](THIRD_PARTY.md)에 있습니다. CozyClay, Godot, Blender와 관계없는 프로젝트입니다.
