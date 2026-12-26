# Acting without footage

How a scene is written by hand: bodies, breath, eyes. All of it is a function of the input: the same file gives the same film.
None of this is in CozyClay; the bodies are compiled by the port of its motion engine.

| step | file (`addons/godot_clay/`) | what it does |
|---|---|---|
| 1 body | `motion3/act.gd` | stand, sit, step, turn, walk up to a place, shift the weight, look, reach, hold; in the world's metres |
| 2 compile | `motion3/compiler/compile.gd`, `motion3/filmed.gd: unrolled` | keys become a take: `hips`, `quats`, `P`, one entry a frame |
| 3 breath | `motion3/life.gd` | breath, slow weight from leg to leg, arms that hang; only for frames in which the person stands or sits (`"walk": true` otherwise) |
| 3a walk | `motion3/stride.gd` | hips, legs and free arms of every written walk, from its list of footfalls (see below) |
| 3a knees | `motion3/knees.gd` | in a filmed walk, and beside a written one, no knee straightens or gives way faster than a real one: the hips come down a little, the foot comes a little less far |
| 3b room | `motion3/room.gd` | a forearm that comes nearer to the trunk than wide sleeves need (2.5 cm) turns out at the shoulder, softly; filmed walkers get it by themselves |
| 3c gestures | `motion3/telling.gd` | what the body does with talk and feeling: a stance and small shifts of weight, hands that speak or rest (one on the other arm, folded, on the hip), nods of who listens; everybody of a scene in one call |
| 4 eyes, head | `motion3/gaze.gd` | rests and jumps, both eyes on the spot, the head after the eyes, blinks |

```gdscript
var a := Act.new(sk, 1.64, 384)                       # height in metres, frames
a.arrive(2, Vector2(-6.25, 1.7), 90, 90, 3.2, 0.6)    # from frame 2 on: 3.2 m on foot to this place
a.shift(150, 172, 0.025, 1.0)                         # weight 2.5 cm to the left
var f := a.walk_to(200, Vector2(-4.0, 3.0), 90.0)      # from where they stand to that place, to face 90 degrees there; f: the frame they stand again

var take := Written.body(sk, a, 384, 7)               # motion3/written.gd: compiles and does steps 2 to 3b; {error, hips, quats, P, scale}

Telling.scene(sk, {"iris": {"take": take, "act": a, "speech": her_line, "feel": [["smile", 0.65, 4.35, 1.75]]}, "finn": his_take}, 384)     # 3c, once, before the eyes: the takes are changed; a take alone is enough

var g := Gaze.new(sk, a.s, 7, 24.0)
var looks := [Gaze.look(0, Vector3(-3, 1.35, 1.9), "way"), Gaze.look(26, his_face, "face")]   # his_face: func(frame) -> Vector3
var channels := g.run(take, 384, looks, {"head": true})                                       # the head goes along: take is changed

```

`her_line` is a `Speech` (see "People who talk"), or left out when nobody speaks. A look at the arms without a picture: `for r in Posture.check(sk, take.P, sk.names.size()): print(Posture.line(r))` (`motion3/posture.gd`) names every stretch in which an arm
is folded, lifted or turned as no person holds it.

`walk_to` goes on from any pose a person stands in. Several in a row make a person who walks about (`tests/motion3/test_walks.gd`: ahead, beside, behind, there and back, round a table). `arrive` is a walk whose end is given, `move` stays for small shifts of the feet.

```gdscript
a.walk_to(10, [Vector2(3, 0), Vector2(3, 2.6)])       # past the first place without a stop, round the corner, to the last
var f := a.walk_to(10, Vector2(3, 0)); a.walk_to(f, Vector2(3, 2.6))      # the same: a walk that begins as the one before it ends goes on (within 4 frames)
a.walk_to(80, Vector2(3, 1.9), 0.0)                   # 0.7 m behind, facing the same way: some steps back, nobody turns round for it
```

### How somebody walks

A walk is one list of footfalls from standing to standing again, made before anything moves: which foot, when it leaves, when it lands, where, turned how. The turn before the walk, the curve, facing about at the end and closing the feet are all steps of that list.

| file (`motion3/`) | what it does |
|---|---|
| `footfalls.gd` | `person(seed, height)`: how somebody walks (step, pace, width of the track, toes, sway, knees, arms, the foot they like to start with). `plan(...)`: tries both feet and every number of steps and takes the cheapest list; inside foot first, a foot opens at most 60 to 70 degrees and closes at most 25 to 30, no foot lands on the other's side. It also weighs turning against going as one stands: up to about 1.2 of the height, facing the same way, somebody goes back in steps back, and aside in steps aside or half turned (by 35, 55 or 75 degrees); up to a third of the height aside is one step, the foot of that side opens and the other one closes, and a quarter turn on the spot is three; 1 to 1.5 m take 2.5 to 3 s, to the left as to the right; where two turns are needed the second takes back the first |
| `footway.gd` | from the list to movement: hips that roll over the standing foot like a pendulum, quickest just after a landing; their turn and drop by the size of each step; heel, ball and toes; the height of the hips from what the knees can do |
| `act.gd` | writes the keys from it; `walks` holds `[first frame, the frame they stand again, the list]` |
| `stride.gd` | after compiling: puts hips, chest, legs and free arms where the list wants them. A walk without a list is left as it was compiled and says so in an error; it never guesses |

- **Who it is.** `a.who = "iris"` gives this person her own walk in every scene. Without a name it is the seed given to `Written.body` (in the scenes `hash(id)`), so everybody walks in a way of his own; the walk is planned again for it, from the same place to the same stand, no later than `walk_to` said.
- **Steps** are 0.38 to 0.43 of the height. On the free part of a way everybody keeps his own; only the first, the last two or three and those in which he turns are shorter, and who slows down shortens them before he takes more time for them. Where the hips run ahead or hang behind, a foot comes down up to 13 % sooner or 15 % later and all that follows goes along with it: also in a sharp corner or in a hurry no step is less than 0.84 of the ones beside it in time. Who stands on one leg goes with the other one, if the way allows it, and otherwise takes more time for it. A scene can name them: `walk_to(f, to, heading, 0.9, {"step": 0.6, "period": 13, "firstStep": "l"})`, metres and frames. A step that is too long for the legs is shortened.
- **Places in a row.** The way is rounded within 0.4 m of a corner and somebody goes slower the sharper it is. With a corner of more than 120 degrees he stops there and turns about. Who shall stand at a place gets more than 4 frames there before the next `walk_to`.
- **Pace.** Arms, and the chest against the hips, swing by the real speed (about 13 degrees at 0.5 m/s, 27 at 1.35, 35 at 2). The quicker somebody shall go, the shorter and quicker his steps get; nobody goes quicker than 2.05 m/s (at 1.81 m of height), whatever is asked, and on a way of 5 m a hurried walk comes to about 1.75 (the usual one to 1.55): longer steps cannot be made on nearly straight legs. There is no run. Before a corner the speed goes off over several steps, not in one.
- **Another pace on the way.** Each `walk_to` of a walk that goes on keeps its own `step` and `period`: `var f := a.walk_to(10, A, NAN, 0.9, slow); a.walk_to(f, B, NAN, 0.9, quick)` quickens from A on, over two or three steps; the footfalls before A stay as they were.
- **The head** goes ahead of a turn by up to about 30 degrees, also when a `look` was written before the walk, and never stands more than 62 degrees against the chest. It takes some frames for it: in a finished body no head changes its turning by more than 2.5 degrees a frame from one frame to the next (`Stride.calm`, over the whole take, wherever a walk, a `look` or a `move` meet). What `gaze.gd` adds afterwards is its own.
- **Trunk and arms** come a little after the hips: pushed aside the trunk stays over the leg that pushes (a degree or two) and the arms go out by 4 to 10; in a quick turn the arms hang back by up to 7.
- **Keys.** `a.now(f)` tells of the body as a whole: its place and which way it faces, without the turn of the hips in each step. That is added when the keys go to the compiler (`a.spec`). A `look` during a walk turns the chest as told.
- **Hands.** An arm that holds or reaches keeps its place (`led`, `fixed`); only free arms swing.
- `tests/motion3/test_stride.gd` measures it: every height and turn, clear feet and shins, no knee at its stop or snapping, no stop between turn and walk, the stance at the end, steps back and aside, corners, pace, the head while turning, knees over their feet. `-- only=ways` runs one part.

## People who talk

`motion3/speech.gd` moves a mouth to a line. It needs the text (Korean as it is written, or simple English) and, when there is one, the sound:

```gdscript
var sp := Speech.new(24.0)
sp.say("안녕, 여기서 뭐 해?", 2.9, 0.0, "res://line1.wav")     # begins at 2.9 s; every syllable lies where the sound has it
sp.say("비 좋아해?", 9.7, 10.8)                              # no sound: spread between the two times
```

- `sp.at(t)` gives the mouth's channels.
- `sp.head_at(t)` gives small nods on the syllable that carries the phrase, `sp.speaks(t)` tells `gaze.gd` who talks (`{"speaks": ...}`), who then looks aside more often.
- `sp.said` lists every syllable with its second and loudness, `sp.skipped` what could not be read (figures: write them out). `say` returns "" or what is wrong.

Lips meet for m, b and p on a picture of the film. A sound file has to be a plain WAV.

## People who were filmed

`motion3/filmed.gd` makes a take from a capture (`capture_clean.gd` cleans it, `steps.gd` finds the steps, `perform.gd` fits the body). `motion3/gait.gd` gives a filmed walker what a camera does not see under clothes:
hips over the standing foot, chest against hips, a standing leg that is nearly straight. `opts.gait` = 0 switches it off. A whole capture at once, eyes included, is `motion3/footage.gd`:

```gdscript
var f := Footage.new(cap); var takes := f.run()       # {who: take}; f.notes and f.warnings say what was found and what looks wrong
```

or without a line of code: `bash addons/godot_clay/bin/clay.sh perform --capture cap.json --out DIR --json report.json`
(`--who anna,ben`, `--shots 1,3`, `--people told.json` for what you know better: `{"anna": {"height": 1.62, "seat": null, "skirt": true}}`). Exit code 0 made, 2 refused, with the reason in the report.

The program that measures a film and writes the capture is not part of this repository: it is not ready for others. The format is below; any tracker can write it.

Whom each one looks at is found from the measured eyes, the faces round them and the camera (`gaze.gd`: `rest_for` first finds how far off the reader is with this person's eyes, then `read`). When a face and the camera
lie equally near the look, it is the face. The lids of such a face stand no wider than they were seen, so a look from under the brow stays one.

Which face the lens is sharp on, when nobody says it: `focus.gd`, `Focus.track(cams, heads, cuts)`. It stays on the face that fills most of the picture and is pulled over when another one clearly counts for more.

A capture is a JSON file; every list has one entry a frame, `null` where nothing was seen. Metres, Y up, degrees.

| field | what it holds |
|---|---|
| `fps`, `frames`, `shots` | `[{"name": "1", "f0": 0, "f1": 72}]`, f1 not included |
| `camera` | `{"pos", "aim", "mm", "roll"}` of every frame, 36 mm film, pictures 1280 x 720 |
| `people.<who>.eyes`, `hips` | the point between the eyes, the middle of the hips: `[x, y, z]` |
| `people.<who>.joints`, `joint_conf`, `px` | `head neck l_shoulder ... r_ankle`: places in the world, how sure (0 to 1), places in the picture |
| `head`, `body_yaw` | where the face looks `[yaw, pitch, roll]`, where the body faces |
| `l_down`, `r_down` | whether the foot stands (true, false) |
| `l_fingers_px`, `r_fingers_px` | the hand's 21 points in the picture |
| `face` | `{"jawOpen": [...], "eyeLookInLeft": [...], ...}`, the 52 usual channels |

## Checks

`tests/motion3/test_life.gd`, `test_room.gd`, `test_gaze.gd`, `test_walks.gd`, `test_steps.gd`, `test_filmed.gd`, `test_speech.gd`, `test_telling.gd` and the `test_telling_*.gd` beside it (all in `tests/run_all.sh`, step 2d). A walk has to have what measured walkers have: chest against hips 7 to 22 degrees, hips tilting 4 to 12, the chest
nodding at most 6.5, the standing knee bent at most 16, no joint that jumps.
