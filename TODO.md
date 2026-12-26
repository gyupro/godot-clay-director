# TODO

[한국어는 아래에 있습니다](#할-일) · Take one, open an issue, send a pull request.

**Good first ones**

- [ ] Run it on Linux, macOS or with Vulkan and tell us what happens
- [ ] Translate `docs/reference.md` into English
- [ ] `tools/gpu_queue.sh`: a waiting command that is killed leaves its lock behind
- [ ] A motion object `{"kit": "sword"}` is taken for a 60 kg block

**Movement**

- [ ] The head glides while walking; the shoulders stay level
- [ ] A raised hand stops dead and freezes
- [ ] Turning on the spot: chest and hips turn as one piece
- [ ] Hands that go with talk are about half as fast as real ones; the trunk never rests
- [ ] Fast swings (a sword, a bat) look stiff
- [ ] The first command takes 3 to 13 seconds longer than the next ones: Godot reads the scripts
- [ ] Work out only what changed in a movement; refuse wrong input early
- [ ] Build the Rust part on Linux and macOS

**Looks**

- [ ] Things that glow stay dark in the cartoon look
- [ ] The cube figure tears at the belly when it bends

**Examples**

- [ ] Truck: the cab a little darker, the driver's build and the thin cigarette smoke closer to the original
- [ ] Stepping stones: rocks, moss and bushes closer to the original; hands that sink into the carried child
- [ ] Town square: the blue car at the right edge, the lines round the figures as strong as the original's
- [ ] CozyClay's other films: night chase, wheelbarrow, subway, maze court

**Use**

- [ ] An MCP server
- [ ] A timing against Blender, the same scene on the same computer

## 할 일

하나 골라 이슈로 알려 주시고 풀 리퀘스트를 보내 주세요.

**처음 하기 좋은 것**

- [ ] Linux, macOS, Vulkan에서 돌려 보고 결과 알려 주기
- [ ] `docs/reference.md` 영어로 옮기기
- [ ] `tools/gpu_queue.sh`: 기다리던 명령을 강제로 끄면 잠금이 남음
- [ ] 동작에 쓰는 물건 `{"kit": "sword"}` 가 60 kg 덩어리로 읽힘

**움직임**

- [ ] 걸을 때 머리가 미끄러지고 어깨가 수평 그대로임
- [ ] 든 손이 뚝 멈춰서 얼어붙음
- [ ] 제자리에서 돌 때 가슴과 골반이 한 덩어리로 돎
- [ ] 말할 때 손이 실제의 절반쯤으로 느리고, 몸통은 쉬지 않고 흔들림
- [ ] 칼이나 방망이처럼 빠르게 휘두르는 동작이 뻣뻣함
- [ ] 첫 명령은 Godot이 스크립트를 읽느라 그다음 명령보다 3~13초 더 걸림
- [ ] 동작에서 바뀐 곳만 다시 계산하기, 틀린 입력은 일찍 거절하기
- [ ] Rust 부분을 Linux와 macOS에서 만들어 보기

**화면**

- [ ] 만화 느낌에서 빛나는 물건이 어둡게 나옴
- [ ] 큐브 인형이 허리를 굽히면 배가 벌어짐

**예시**

- [ ] 트럭: 운전석을 조금 더 어둡게, 운전사 몸 모양과 가는 담배 연기를 원본에 더 가깝게
- [ ] 징검돌: 바위, 이끼, 덤불 모양을 원본에 더 가깝게, 안을 때 아이 몸에 파묻히는 손
- [ ] CozyClay의 나머지 영상: 마을 광장, 밤 추격, 손수레, 지하철, 미로

**쓰기**

- [ ] MCP 서버
- [ ] 같은 장면, 같은 컴퓨터에서 Blender와 시간 비교
