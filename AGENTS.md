# AGENTS.md — using godot_clay as an agent

godot_clay turns text into deterministic frames in Godot 4: JSON or a short GDScript in, numbers and pictures out.
Every value is a pure function of the frame number, so a single still equals that frame of a full render.

**Never start and quit Godot for each drawing.** `clay.sh` keeps one open by itself; a script of your own does not, unless you draw it as section 1 says ("A script of your own").

**Pick the path first.** Each is written in its own way:

| What is asked for | Path |
|---|---|
| A figure without a face among boxes, and a camera that moves | sections 3 to 5: **one JSON file** (cue sheet + props + camera blocks) |
| Hands that take and hold things, feet that must stay planted, a move that is judged | section 9: a motion spec (JSON), `clay.sh motion` |
| A skeleton for a mesh, weights, IK, layers, another character's file | section 7: `clay.sh rig` |
| A new scene or a short film written in one go, seen after every change | the tools of `demo/cozy/kit/mcp.py` (section 11): **the fastest way** |
| Things, lamps, words, cut-outs, sculpts; a CozyClay scene file | section 10: commands (JSON), `clay.sh stage` |
| The user wants to watch and change a scene by hand while you work on its file | `clay.sh edit --scene s.json`: a window that shows every change of the file, selects, drags, undoes and keeps notes; without a window `--op notes.json` with `{"op": "notes"}` reads the marks |
| Shot list, cut list (OTIO), USD camera, prompts for a video AI | docs/reference.md "샷과 내보내기": GDScript calls, no command |

`docs/reference.md` (Korean) is the full reference. This file is the working loop, the recipes and the traps.
**Changing the engine itself? Read `CODING.md` first**: movement calculations in Rust, everything else in Godot, and the other rules.
Look up exact keys there: camera blocks "카메라 블록 레퍼런스", cues "모션 › 큐 시트", motion specs "모션 3", look "CozyClay 룩".

## 1. Setup (once per machine)

- `.clay.env` in the repo root (not committed): `GODOT` (needed); optional `CLAY_DRIVER`, `COZYCLAY`, `CLAY_WRAP`, `BLENDER` (only for `tests/rig`).
  Copy `clay.env.example`. Checked with the Godot 4.8 console exe and `d3d12` on Windows.
- `CLAY_WRAP="bash <this folder>/tools/gpu_queue.sh"` makes all that draws wait in line, one program at a time, also when several agents work at once.
  `bash tools/gpu_queue.sh --list` shows who draws and who waits.
- **Godot stays open between commands** (`addons/godot_clay/bin/stay.sh`): the first one reads the scripts, the next ones begin at once. With `clay.sh` there is nothing to do for it: changed films and data are read anew,
  a changed engine file starts a new one. `CLAY_STAY=0` turns it off, `bash addons/godot_clay/bin/stay.sh end` closes it. What a script keeps in a `static var` has to begin anew for the next job: `tests/test_stay.gd` checks that.
- **A script of your own** (a set, a thing, a test picture): never `"$GODOT" --path .. scene.tscn` with a `quit()` at the end, that starts Godot anew for every correction. Hand it to the one that stays open, from the first drawing on:
  ```gdscript
  # out/<name>/job.gd: small, never changed again. A changed job.gd itself is NOT read anew; what goes through Live.path is
  extends Node
  const Live := preload("res://addons/godot_clay/cli/live.gd")
  func run(given: PackedStringArray) -> int:
  	var film: Node = load(Live.path("res://out/<name>/film.gd")).new(); add_child(film)
  	await film.draw(given); return 0          # draw() saves the pictures; no quit()
  ```
  ```bash
  . ./.clay.env; $CLAY_WRAP bash addons/godot_clay/bin/stay.sh "$GODOT" "$PWD" 120 pictures-d3d12 1700,955 res://out/<name>/job.gd      # Git Bash: "$(pwd -W)" for "$PWD"
  ```
  The film names its other scripts in full (`res://..`), or they are not read anew. Work inside this project (`out/`, `shots/`): a new Godot project beside it has none of this.
- `CLAY_PICTURES=webp` writes the pictures as lossless WebP (up to a third smaller, slower to save); default `png`. Reports and messages say the real file names.
- `bash tools/fetch_anims.sh` downloads the CC0 clip libraries into `assets_src/anim/`.
  Without them `do` and `gait` are skipped with a warning; walk, sit, reach and look still work.
- The mannequin `.fbx` is read from the CozyClay install (`$COZYCLAY/dist/models`).
  Without it a proxy figure slides along the path without moving its legs, and a warning says `no file for model`. That is normal when CozyClay is not
  installed; when it is, `COZYCLAY` points to the wrong place. The figures of `clay.sh motion --figure man` do not need it.

## 2. Bodies written in code

`docs/acting.md`: `Act` writes a body in metres and frames (stand, sit, walk to a place, look, reach), `Written.body` turns it into a movement. Whole films with a set, people and cameras: `demo/cozy/kit/README.md`.

## 3. The loop (one JSON file, the faceless figure)

1. **Write the shot file.** Copy `demo/motion_demo.json` to `shots/<name>.json`.
   It holds `cast`, `seats`, `targets`, `props` (boxes, `"surface": true` = a hand may rest on it), `cues` and `camera`.
   For anything non-trivial, generate it from a small Python script like `tools/make_motion_demo.py`.
   Place props relative to seats in code so they cannot drift apart.
2. **Check numbers first (cheap, headless, no GPU):**
   ```bash
   bash addons/godot_clay/bin/clay.sh info --scene res://demo/motion_demo.tscn --camera shots/<name>.json \
        --frames keys -- motion_sheet=res://shots/<name>.json 2>/dev/null
   ```
   - For every frame you care about: `subjects.<id>.in_frame` must be `true`, and `screen` must be where you want it.
     `[0.5, 0.33]` is centre on the upper third; `[0,0]` is top-left.
   - Check `mm` and `move` (e.g. `push-in`) match the intent.
   - `errors` must be `[]`. Exit codes: 0 ok, 2 bad input, 3 unusable block (see `blocks[].error`).
3. **Then look at stills (renders, a few seconds each):**
   ```bash
   bash addons/godot_clay/bin/clay.sh stills --scene res://demo/motion_demo.tscn --camera shots/<name>.json \
        --frames blocks --size 960x540 --out out/<name> --look clay -- motion_sheet=res://shots/<name>.json
   python tools/motion_sheet.py out/<name> out/<name>/sheet --cols 4 --per 16
   ```
   Open the PNGs and check for:
   - feet through the floor or sliding;
   - twisted legs after sharp turns;
   - a hand through a surface;
   - a figure cut off at the frame edge or hidden behind a prop. `in_frame` does NOT know about occlusion.
4. Fix the JSON and repeat. Only render a full sequence when the stills are right.

`--frames` takes `0,48,95` / `0..95:12` / `blocks` (start, middle and end of each camera block) / `keys` / `all`.
Report goes to stdout, Godot noise to stderr.

**Many shots (a dozen or more): use `clay.sh batch --batch jobs.json`** instead of one `stills` per shot.
One Godot launch renders every job in turn (no window flash per shot, startup once); a failing job is recorded and skipped.
Job format and the report: docs/reference.md "배치". Host scenes must read their `key=value` args with `ClayStage.user_args(self)`,
not `OS.get_cmdline_user_args()`, or `extra` (e.g. `motion_sheet`) will not reach them. Still one Godot process at a time.

## 4. Words → JSON recipes

Units:
- Camera: metres, angles in degrees, lens mm on a 16:9 36 mm gate.
- Cues: metres, angles in **radians**.
- `yaw` 0 faces +Z. Blocks cover `[from, to)`; a later block wins an overlap.

| Intent | JSON |
|---|---|
| "slow push-in on hero" | `{"from":0,"to":96,"mode":"keys","anchor":"hero","keys":[{"f":0,"pos":[2.5,1.6,5],"aim":"hero","mm":28},{"f":95,"pos":[0.9,1.55,2.2],"aim":"hero","mm":50}]}` |
| "orbit around her while she talks" | same `keys` with the two `pos` at different angles around `anchor` (default `interp: "dolly"` swings around the anchor) |
| "follow him from behind as he walks" | `{"from":0,"to":120,"mode":"follow","who":"hero","distance":3,"height":1.6,"orbit":0,"mm":35}` (`orbit` 180 = in front, ±90 = side) |
| "tracking shot along the corridor" | `{"mode":"rail","path":[[x,z],[x,z],...],"aim":"hero","mm":30}` |
| "handheld feel" / "dutch angle" | add `"shake":0.6` / `"roll":8` (or `[0,8]` to tilt during the move) to any block |
| "walk to the chair and sit" | `{"f":10,"who":"hero","move":"chair.front"}`, then `{"f":F+2,"who":"hero","turn":<seat yaw>}`, then `{"f":F+16,"who":"hero","sit":"chair"}` |
| "looks at the box, puts a hand on it" | `{"f":..,"who":"hero","look":"surface:box"}`, then `{"f":..,"who":"hero","reach":"L","to":"surface:box","contact":"top","dur":14,"hold":26}` |
| "gives a thumbs up" / "runs off" | `{"f":..,"who":"hero","do":"thumbs_up","dur":60}` / `{"f":..,"who":"hero","move":[[x,z],"far"],"gait":"run"}` |

The clip short names are in `addons/godot_clay/motion/clips.json` → `aliases`. Full clip list: docs/reference.md "클립과 라이선스".
**There is no wave clip.** Only 9 of 87 clips were checked by eye (docs/reference.md lists them). Still-check any other clip before you rely on it.

## 5. Traps (all hit in practice)

- **Lower-body cues queue.** `move turn sit stand rise` run one at a time; a cue that starts early waits.
  Leave room: frames for a walk ≈ distance / 1.2 m/s × 24.
- **Turns over about 100° inside a `move`** twist the legs. Put a `turn` cue before the walk.
- **Sit from `"<seat>.front"`**, facing away from the seat, or the hips slide.
- **Follow cam goes through walls and props.** No collision and no occlusion test. Check stills; change `orbit` / `distance`.
- **Follow cam cuts feet** on a full-body walk: lower `aim_height` (default 1.35) or raise `distance`.
- **Keys camera loses a moving subject.** `dolly` keys aim at the anchor between keys. For a subject that moves a lot, use `aim: "hero"` on the block, or `follow`.
- **Camera eye height ignores crouch / roll clips.** It comes from the motion plan only.
- **`gait: "run"` and `legs: "clip"` can slide the feet slightly.** That was not measured.
- First launch of a scene bakes the clips it uses (~1 s). There is no disk cache.
- A GDScript parse error makes Godot hang until `CLAY_LIMIT` (300 s). If a command "hangs", read stderr.

## 6. Rules

- **Godot stays open while you work.** No start and quit per drawing, also not for a script of your own (section 1). Before the second drawing ask: did the first one end Godot? Then change that first.
- **One Godot that draws at a time.** Two at once can run a small graphics card out of memory. Never run two `stills` in parallel, or let `CLAY_WRAP` put them in line (section 1).
- **On Windows use the D3D12 renderer** (`CLAY_DRIVER=d3d12`): the only one checked. Elsewhere leave it unset.
- **Don't touch the addon or the demos** for a shot. Shots go in `shots/` (or the host project), renders go in `out/` (gitignored).
  Change `addons/` only when the task is to change the library. Then run `bash tests/run_all.sh` (or `--no-gpu`) and add no new FAIL: with Node, CozyClay and
  the downloaded clips there is none; without them many checks fail or are skipped from the start.
- **Licence:** the addon is AGPL-3.0 (CozyClay port). Clips are CC0 (see `THIRD_PARTY.md`).
  Do not add Mixamo downloads or non-commercial (CC BY-NC) assets.
- **One MCP server**, for scenes: `demo/cozy/kit/mcp.py` (section 11). For all else `clay.sh` is the interface.

## 7. Rigging, posing, layers (`addons/godot_clay/rig/`)

Use it for what Blender's armature tools do: a skeleton for a mesh, weights, constraints, IK, curves, NLA layers, another character's file.
Not for filming a scene with the mannequin (cues, section 3) and not for motion3 takes (`motion3/pipeline.gd`), though a take can be played on any character here.

1. Write a sheet (keys: header of `rig/sheet.gd`; example: `demo/make_rig_demo.py`, which writes `demo/rig_demo.json`).
2. `clay.sh rig check --sheet hero.json`: `bad` must be `[]`; exit codes 0 ok, 2 bad input, 3 read but cannot work. Per move read
   `goals` (mm an IK end is from its goal), `limits.*.over` (degrees), `floor.lowest_mm` / `slide_mm`, `joints.*.volume` (1 = as at rest).
3. `clay.sh rig bind | export --sheet hero.json --out hero.glb`, then stills: numbers do not show a twisted forearm.

| Intent | Code |
|---|---|
| weights for a mesh | `var w := Weights.heat(RigMesh.from(mesh), armature); w.normalize(); add_child(Bind.bind(mesh, armature, w).skeleton)`; read `w.report` |
| a foot that stays | `{"bone": "shin.L", "type": "ik", "chain": 2, "target": "foot_goal.L", "pole": "knee_goal.L", "pole_angle": -90}` |
| look at something | `{"bone": "head", "type": "damped_track", "target": [0, 1.6, 2], "track": "z"}` |
| the other side of a pose | `PoseTools.paste(pose, PoseTools.copy(pose), true)` |
| let go of IK without a jump | `PoseTools.switch(armature, action, rules, which, frame, false)` |
| a wave over a walk | `Nla.pose_at(armature, [{"strips": [walk]}, {"strips": [{"action": wave, "start": 20, "blend": "combine", "blend_in": 6}]}], f)` |
| a character from a file | `var c := Import.load_file("hero.glb"); var who := Humanoid.find(c.armature)`; read `who.notes` before you trust it |
| a motion3 take on it | `Take.animation(Take.fit(c.armature, who, sk, {"parts": c.parts}), motion.frames)` |
| a foot, a hand or a head for one move only | `"moves": {"wave": {"rules": [...], "switch": [{"bone": "forearm.R", "f": 86, "to": "fk"}]}}`; example: `demo/rig_hold.json` |

Traps: a pole angle is about the first bone's X axis (a leg that points down with the knee to the front: -90); limits are given for the left side and mirrored
when the name has no side; bones with sizes that differ per axis above a turned bone give slanted frames, on which some constraints are only near Blender's (up to 28 cm; a warning says so once).
`motion3/rigs/` compiles a new take for an adapted skeleton; `Take` puts a finished take on a body. A hand let go has to draw back before it drops, or it goes
through what it held: look at the frames after a switch.
`bash tests/rig/run.sh [set]` compares with Blender itself (`BLENDER` in `.clay.env`).

## 8. Using it in another Godot project

Copy `addons/godot_clay/` to `res://addons/godot_clay/`.

For the CLI to drive a scene, implement on its root:
- `clay_apply(f)`;
- `clay_subject(id, f)`, which must be pure;
- optionally `clay_frame_range()`, `clay_fps()`, `clay_subjects()`, `clay_targets()`;
- if it reads its own `key=value` args, read them with `ClayStage.user_args(self)` so batch mode can give each shot its own.

`demo/motion_demo.gd` is the template: it builds props, motion, look and camera from one sheet. docs/reference.md "장면이 구현할 인터페이스" has the full table.

## 9. Motion specs (`motion3/`, the CozyClay 3.3 engine)

The cue sheet above is one way to move a figure. The other is a **motion spec**: keys, skills, objects and goals in one JSON,
compiled into a take, repaired where it can be, and judged. Use it when hands hold things, feet must stay planted, a ball is caught,
or you want to be told what is wrong with a move. docs/reference.md "모션 3" is the reference; `demo/motion3_demo.json` is the smallest full example.

1. Write `shots/<name>.json`: `{"model": "x-bot-tpose", "scene": [...], "spec": {"schema": "cozyclay.motion-spec.v1", "fps": 24, "frames": "auto", "use": [...], "goals": [...]}}`.
   Metres, **degrees** (not radians as in cues), `yaw` 0 faces +Z.
2. Compile, no picture: `bash addons/godot_clay/bin/clay.sh motion --spec shots/<name>.json 2>/dev/null`.
   - Exit code 2: `error` lists every wrong field with its path. Fix them all, then compile again.
   - `summary` first, then `qa.groups[]`: `kind`, `subject`, `hint` (what to change) and often `patch` (a JSON patch that does it).
   - `qa.goals[].ok` must be `true`. A take with 0 issues and a missed goal is not done.
   - `fixed` says what the engine changed by itself; `"fix": false` in the spec turns that off.
3. Look: add `--out out/<name>` (nine stills; `--frames 0..240:24`, `--figure man`, `--view 215` to see it from the other side).
   Check elbows, hands on things, and feet. QA does not know what looks good. Exit code 2 here: the stage could not start, stderr says why.
4. Stuck on the same problems: `--repair 4` tries the offered patches and small changes and keeps what makes the whole better; read `repair.applied`, then put `repaired` in your file.
   To change a finished one: `Motion3.key_object(request, r, args)` keys a held object or a hinge by hand; a take that is kept (`--take FILE`,
   `Motion3.store(path, request)`, `"install": true`) is repaired without being asked (2 rounds, 1 when the
   file is there already; `"repair": false` stops it) and loses every key QA does not miss, as in the original, and that can be a pose you set by hand: read `repair` and
   `thinned` in the answer, and put `"thin": false` (or `{"within": 0.02}`) in the request when the poses matter; `edit_carry.gd onto(old, new)` keeps the cuts.
5. In a scene: `Player.new().setup(take, figure, {"torch": $Torch})`, then `apply(f)`; or `motion3/motion_stage.tscn` with `spec_file`.

For stills that show an action from the side it can be read from: `views.gd view_cameras(r.motion, ["front", "side"], frames, ["joint:RightHand"])`.
`describe.gd describe("essentials")` is the whole spec on one page, `describe(topic)` one part with an example. `take_source.gd open(path)` reads the motions of a CozyClay project file.
Skills: `standIdle walkTo reachGrip sitInSeat exitCar flip smokeCigarette hitReaction throwObject catchObject`; arguments in `motion3/skills/info.gd`.
`walkTo`, `reachGrip` and most others need a standing pose before them: start with `standIdle` at `f0: 0`.
There is no skill for turning on the spot, sitting on a stool or lifting the arms: copy `demo/moves/turn_on_spot.json`, `sit_stand.json`,
`arms_up.json` and change the numbers. `walk_turn.json` and `take_hold.json` there are the pattern for a walk with a turn and for picking a thing up and putting it back.
`arms` in the answer is ours, not QA: stretches where an arm does not look like a person's. A hand raised by `armw_*` alone goes straight through the shoulder and the
arm folds up halfway; the entry then has a `key` (middle of the switch, `armw_*` 1, a point in front of the chest). Add it to `spec.keys` and compile again.
One thing nothing reports: `armw_*` must be 1 before `reachGrip` starts if keys guide the hand to it (a switch within 2 frames is a jerk).
Put `"fix": {"easeGrip": true}` in a spec whose hand is seen taking something: without it the hand makes a fist inside the object and the fingers jump onto it in one frame, as in the original.
Aim `reachGrip` at the object's side (`define.local` off its axis by about its radius less 1 cm), not at its middle: aimed at the middle the palm itself is in the object, and QA then reports `CONTACT` for the 3 frames before the grab (it measures to the middle until the grab).
A long take with all repairs can compile for some seconds; `"fix": {"self": false}` leaves out the slowest one.

Changing `addons/godot_clay/motion3/`: `bash tests/motion3/run.sh <set>` compares with the original run in Node
(`joints hands pose channels compile qa fix spec pipeline repair rigs take figure player moves posing own tools kept texts source samples views pose_ops physics native`; `own` is what CozyClay has not; `fix:2/6` runs one of six parts, `refs` writes the Node side first, without Godot).
The slowest calculations exist a second time in Rust (`native/clay_rs`, `bash native/build.sh`; docs/reference.md "The compiled part"): the scripts work without it (`CLAY_NATIVE=0`
switches it off), so change both or neither, and `bash tests/motion3/run.sh native` holds them together to the last bit.
Hair and cloth that swing: `swing/swing.gd` with `native/clay_rs/src/swing.rs`, held together by `tests/test_swing.gd`; docs/reference.md "Hair and cloth that swing".
Lumps on clay surfaces: `look/sculpt_detail.gd` with `native/clay_rs/src/detail.rs`, held together by `tests/test_detail.gd`.
`tests/run_all.sh` runs the short ones (`joints hands pose channels take`); after a change to playback, sizes or rigs also run `rigs player moves`.
A function kept in an object must not capture that object (`sk.cache.f = func(): sk…`): it is never freed.
Never raise a tolerance to make it pass. A take that needs slack must be on the test's `EXPECTED` list with its measured distance.
The listed takes are **not equal** to the original, only no further off than the original is from itself when its joints move by 1 micron.

## 10. Scenes: things, lamps, looks (`stage/`, the CozyClay 3.3 set)

A CozyClay scene file (a scenes document, a `.cclayproject`, or `{objects, stage, camera, files}`) can be read, changed by commands, drawn and measured
without the editor. docs/reference.md "무대" is the reference.

1. Write commands, one after the other: `[{"do": "object.add", "args": {"kind": "cube", "name": "Crate", "placement": {"x": -1.5, "z": 2}}}, ...]`.
   What each takes is in `stage/data/command_schemas.json`. A picture or model of this computer: `asset.import` with `{"file": "chair.glb", "placeAs": "mesh" | "cutout" | "backdrop"}`. A sculpt against a picture:
   `sculpt.compare` with `{"id", "reference": {"file": "jug.png"}, "yaw"?, "candidates"?}` gives a score, what is missing where and which part sticks out; nothing is changed by it.
   Several things that belong together: `objects.arrange` with `{"ops": [..]}`, where a later step names what an earlier one made (`position.relativeTo` + `side` + `gapM`, `onObject`, `between`; `facing.towardId`);
   its `warnings` say what overlaps. Ids are given by `object.add`: read them in the report (`affectedIds`), do not guess them.
2. `clay.sh stage --scene s.json --do do.json --json report.json` (headless; the changed scene goes back into `s.json`, `--save FILE` or `--save none` sends it elsewhere or nowhere).
   Exit code 2: a command was refused, nothing was written, `error` says which and why, in the original's words. The report is another file than the commands.
3. Draw it: `clay.sh stage --scene s.json --out still.png` (`--at 0,24` for frames). It takes its turn at the graphics card like `stills`. Look at the picture.
4. Ask instead of guessing from the picture: `facts.gd` (`placement_checks`: floating, standing in each other; `occlusion_of`; `framing_checks`), `light_facts.gd` (which lamp reaches a face).

Rules: y 0 is the floor and a thing's `y` is its underside; angles in degrees; at most 16 lamps are drawn and 4 of them cast a shadow, the report names the others.
A scene of 3.3.10 is lit by `stage/build/stage_set.gd`, our own shots by `look/clay_look.gd apply_stage` (the looks of 3.2.2): do not mix them under one root.
Every value is a function of the frame alone; never keep state between frames.

## 11. Scenes in one go: the MCP tools (`demo/cozy/kit/mcp.py`)

`claude mcp add godot-clay -- python <this folder>/demo/cozy/kit/mcp.py` (`--film NAME`, `--warm`: opens Godot at once and not with the first picture). Python 3.9 or later, nothing to install.
`clay_write` and `clay_edit` save, check, draw and answer with the picture, in about a second once Godot is open. Then there is no `run.sh check`, `draw` and opening of a PNG.

- The words of a scene are in the description of `clay_write` (`demo/cozy/kit/guide.txt`): do not read the kit's README first. `clay_words` gives the rest when a scene needs it.
- What is written is `demo/cozy/<film>/film.gd`, a normal film: `bash demo/cozy/run.sh <film> film` makes the video. A film written by hand is not overwritten.
- `mottle` and `grain` of `mat()` lay stains and grain on a surface (`box`, `ball`, straight `cyl`).
- Changed `guide.txt`, `sketch.gd` or `mcp*.py`: `python tests/test_mcp.py`.
