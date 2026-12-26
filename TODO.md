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
- [ ] Work movements out faster: only what changed, on several CPU threads, wrong input refused early
- [ ] Self-repair of a hard movement can take minutes

**Looks**

- [ ] Things that glow stay dark in the cartoon look
- [ ] The cube figure tears at the belly when it bends

**Examples**

- [ ] Town square: the people
- [ ] Truck: the smoke; the driver's left hand 30 cm off the wheel; the fall at the end goes through the floor; light closer to the original
- [ ] Stepping stones: shapes of the rocks, moss and bushes closer to the original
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
- [ ] 동작 계산 빠르게 하기: 바뀐 곳만 다시 계산, CPU 여러 개 쓰기, 틀린 입력은 일찍 거절
- [ ] 어려운 동작은 스스로 고치는 데 몇 분씩 걸림

**화면**

- [ ] 만화 느낌에서 빛나는 물건이 어둡게 나옴
- [ ] 큐브 인형이 허리를 굽히면 배가 벌어짐

**예시**

- [ ] 마을 광장: 사람 넣기
- [ ] 트럭: 연기, 핸들에서 30 cm 떨어진 운전사 왼손, 바닥을 뚫는 마지막 넘어짐, 원본에 더 가까운 조명
- [ ] 징검돌: 바위, 이끼, 덤불 모양을 원본에 더 가깝게
- [ ] CozyClay의 나머지 영상: 밤 추격, 손수레, 지하철, 미로

**쓰기**

- [ ] MCP 서버
- [ ] 같은 장면, 같은 컴퓨터에서 Blender와 시간 비교
