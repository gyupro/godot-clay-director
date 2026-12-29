#!/usr/bin/env bash
# tests/run_all.sh — every check of godot_clay, one Godot process at a time.   bash tests/run_all.sh [--no-gpu]
# License: AGPL-3.0-or-later (godot_clay).
#   headless (no GPU):  1 parity with CozyClay (node + the cozyclay package)   2 engine / bridge / files (tests/test_rig.gd)
#                       3 the CLI's info report on the demo                    4 optional: CLAY_SHEETS=<folder of *.json>
#                         real sheets through the byte splice (add, add, remove = the original bytes)
#                       2b the look against CozyClay's own values: pattern tiles, presets, tints, auto colour, stage
#                          looks (tests/test_look.gd); effects and sculpt geometry when out/npm has three 0.187
#                       2c the motion system on the demo sheet (tests/test_motion.gd) and the CLI's info on it
#                       2d what must stay still on the living body and what must move (tests/motion3/test_life.gd)
#                          and people filmed: their steps, their eyes, arms beside the trunk, the whole body made from a made-up film (tests/motion3/test_steps, _gaze, _room, _footage, _filmed.gd); where the lens is sharp (_focus)
#                       2e the 3.3 motion engine: its demo compiled by the CLI, and the port against CozyClay 3.3.10 itself
#                          (CLAY_LIVING="..." names the tests of 2d, "" for none.) The motion sets: (tests/motion3/run.sh; CLAY_MOTION3="..." names the sets, "all" for every one: 15 min and more)
#                       2f things, lamps, cut-outs, scene files and commands against CozyClay 3.3.10 (tests/stage/run.sh; CLAY_STAGE="..." names the sets, "all" for every one: 7 min)
#                       2g shots, cuts and what goes out of a film against CozyClay 3.3.10 (tests/export/run.sh; CLAY_EXPORT="..." names the sets, "all" for every one that draws nothing;
#                          "travel" compiles many motions: CLAY_PART=1/6 names a part of it, and its reference takes Node 8 min)
#                       2h clay.sh perform: a made-up capture becomes a take, somebody who is not in it is refused
#                       2i rigging, posing and curves against Blender itself (tests/rig/run.sh; CLAY_RIG="..." names the sets, "all" for every one, "" for none; needs BLENDER)
#   with a window (off screen; skipped with --no-gpu):
#                       5 CLI stills: PNGs written, a frame rendered alone == the same frame rendered among others; stills of a motion spec
#                       6 the camera tool's scripted runs: demo, follow, smoke
#                       7 the look: stills with --look, the look demo; and, when out/look_compare/cozyclay holds frames
#                         captured from CozyClay, the same shots drawn here and compared pixel by pixel
#                       8 motion demo stills: a frame drawn alone == the same frame drawn among others
# Env: GODOT, CLAY_DRIVER, CLAY_WRAP, COZYCLAY (or .clay.env, see addons/godot_clay/bin/clay.sh). Output: out/test/.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
# shellcheck disable=SC1091
[ -f .clay.env ] && . ./.clay.env
export CLAY_PICTURES=png GODOT="${GODOT:-godot}" CLAY_DRIVER="${CLAY_DRIVER:-}" CLAY_WRAP="${CLAY_WRAP:-}"
CLAY="bash addons/godot_clay/bin/clay.sh"
T="$ROOT/out/test"
# the references of tests/motion3 and tests/export stay: each carries the checksum of what it was made from
mkdir -p "$T"; find "$T" -mindepth 1 -maxdepth 1 ! -name motion3 ! -name export -exec rm -rf {} +; : > out/.gdignore
FAILS=0
step() { echo; echo "=== $1"; }
res() { if [ "$1" = 0 ]; then echo "--- PASS: $2"; else echo "--- FAIL: $2"; FAILS=$((FAILS + 1)); fi; }

step "1 parity with CozyClay"
bash tests/parity.sh | tail -25; res "${PIPESTATUS[0]}" "parity"

step "2 engine, scene bridge, files"
timeout 120 "$GODOT" --headless --path . -s res://tests/test_rig.gd -- tmp="$T/files" 2>&1 | grep -a "^\[rig\]\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "test_rig"
timeout 120 "$GODOT" --headless --path . -s res://tests/test_swing.gd 2>&1 | grep -a "^\[swing\]\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "test_swing"
timeout 120 "$GODOT" --headless --path . -s res://tests/test_detail.gd 2>&1 | grep -a "^\[detail\]\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "test_detail"
timeout 120 "$GODOT" --headless --path . -s res://tests/test_opens.gd 2>&1 | grep -a "^\[opens\]\|Parse Error"; res "${PIPESTATUS[0]}" "test_opens"
timeout 120 "$GODOT" --headless --path . -s res://tests/test_stay.gd 2>&1 | grep -a "^stay:\|^FAIL\|Parse Error"; res "${PIPESTATUS[0]}" "test_stay"
for et in test_edit_watch test_edit_session test_edit_guard test_edit_notes test_edit_live test_edit_input; do
  timeout 60 "$GODOT" --headless --path . -s "res://tests/edit/$et.gd" > "$T/$et.log" 2>&1
  rc=$?; [ $rc = 0 ] && grep -aq "DONE checks=.* fails=0\|PASS test_edit_notes" "$T/$et.log" && ! grep -aq "FAIL\|SCRIPT ERROR\|Parse Error" "$T/$et.log"; res $? "$et"
done

step "2b look: values against CozyClay"
export COZYCLAY="${COZYCLAY:-$(npm root -g 2>/dev/null)/cozyclay}"
node tests/look_parity.mjs "$COZYCLAY" "$T/look_ref.json" && timeout 120 "$GODOT" --headless --path . -s res://tests/test_look.gd -- ref="$T/look_ref.json" 2>&1 | grep -a "^\[look\]\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "look values"
if [ -d out/npm/node_modules/three ]; then
  node tests/effects_parity.mjs 2>&1 | grep -av "^$" | tail -3; res "${PIPESTATUS[0]}" "effects against CozyClay"
  node tests/sculpt_parity.mjs run 2>&1 | grep -a "DONE" | tail -2; res "${PIPESTATUS[0]}" "sculpt against CozyClay"
else
  echo "skipped: effects and sculpt parity need three 0.187 in out/npm (npm install --prefix out/npm three@0.187 three-bvh-csg three-mesh-bvh)"
fi

step "2c motion: determinism, planted feet, the camera's subject"
if [ -f "$COZYCLAY/dist/models/y-bot-tpose.fbx" ]; then
  [ -d assets_src/anim/quaternius_ual1 ] || echo "note: no clips in assets_src/anim (bash tools/fetch_anims.sh): the procedural layers are tested alone"
  timeout 200 "$GODOT" --headless --path . -s res://tests/test_motion.gd 2>&1 | grep -a "^\[motion\]\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "test_motion"
  CLAY_LIMIT=120 $CLAY info --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 0,60,200,340 --json "$T/motion_info.json" > /dev/null 2> "$T/motion_info.log"; rc=$?
  node -e '
  const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const bad = [];
  if (r.frames.length !== 4 || !r.blocks.every((b) => b.ok)) bad.push("frames / blocks");
  for (const f of r.frames) if (!f.subjects.hero || !f.subjects.hero.in_frame) bad.push(`hero is not in frame at f${f.f}`);
  const x = r.frames.map((f) => f.subjects.hero.pos ? f.subjects.hero.pos[0] : NaN);
  console.log(bad.length ? "bad: " + bad.join("; ") : `motion info: hero in frame on ${r.frames.length} frames (${r.frames.map((f) => f.mode).join(", ")})`);
  process.exit(bad.length ? 1 : 0);' "$T/motion_info.json"; rc2=$?
  [ $rc = 0 ] && [ $rc2 = 0 ]; res $? "cli info on the motion demo (exit $rc)"
else
  echo "skipped: the mannequin file is not there (COZYCLAY=$COZYCLAY)"
fi

step "2d the living body: what stays, what moves"
# these tests do everything before the first frame: --quit-after ends one that did not load, instead of the time limit
timeout 60 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_life.gd 2>&1 | grep -a "^\[m3 life\]\|SCRIPT ERROR\|Parse Error" | tee "$T/life.log"; grep -q "DONE fails=0" "$T/life.log"; res $? "test_life"
timeout 170 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_telling.gd 2>&1 | grep -a "^\[m3 telling\]\|SCRIPT ERROR\|Parse Error" | tee "$T/telling.log"; grep -q "DONE fails=0" "$T/telling.log"; res $? "test_telling"
timeout 170 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_telling_wait.gd 2>&1 | grep -a "^\[m3 telling wait\]\|SCRIPT ERROR\|Parse Error" | tee "$T/telling_wait.log"; grep -q "DONE fails=0" "$T/telling_wait.log"; res $? "test_telling_wait"
timeout 170 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_telling_talk.gd 2>&1 | grep -a "^\[m3 telling talk\]\|SCRIPT ERROR\|Parse Error" | tee "$T/telling_talk.log"; grep -q "DONE fails=0" "$T/telling_talk.log"; res $? "test_telling_talk"
timeout 170 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_telling_hands.gd 2>&1 | grep -a "^\[m3 telling hands\]\|SCRIPT ERROR\|Parse Error" | tee "$T/telling_hands.log"; grep -q "DONE fails=0" "$T/telling_hands.log"; res $? "test_telling_hands"
timeout 170 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_telling_crowd.gd 2>&1 | grep -a "^\[m3 telling crowd\]\|SCRIPT ERROR\|Parse Error" | tee "$T/telling_crowd.log"; grep -q "DONE fails=0" "$T/telling_crowd.log"; res $? "test_telling_crowd"

# a long one runs in parts: <test>:<its argument>
for q in ${CLAY_LIVING-steps gaze walks stride:third=1 stride:third=2 stride:third=3 room footage focus filmed speech}; do
  t=${q%%:*}; a=${q#"$t"}; a=${a#:}; l="$T/m3_${q//[^a-z0-9]/_}.log"
  timeout 170 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_$t.gd ${a:+-- "$a"} 2>&1 | grep -a "^PASS\|^FAIL\|^\[$t\]\|SCRIPT ERROR\|Parse Error" > "$l"; grep -a "FAIL\|ERROR\|Error" "$l"; grep -q "^\[$t\] FAILS=0" "$l"; res $? "test_$t $a"
done

step "2e the 3.3 motion engine"
timeout 60 "$GODOT" --headless --path . -s res://tests/motion3/test_walk_preflight.gd > "$T/walk_preflight.log" 2>&1
rc=$?; [ $rc = 0 ] && grep -aq "DONE checks=.* fails=0" "$T/walk_preflight.log"; res "$?" "test_walk_preflight"; grep -a "^\[walk preflight\]\|SCRIPT ERROR\|Parse Error" "$T/walk_preflight.log"
CLAY_LIMIT=120 $CLAY motion --spec demo/motion3_demo.json --json "$T/motion3.json" > /dev/null 2> "$T/motion3.log"; rc=$?
node -e '
const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")), bad = [];
if (r.error) bad.push(r.error);
if (!(r.frames > 0)) bad.push("no frames");
console.log(bad.length ? "bad: " + bad.join("; ") : `demo: ${r.summary}`);
process.exit(bad.length ? 1 : 0);' "$T/motion3.json"; rc2=$?
[ $rc = 0 ] && [ $rc2 = 0 ] && ! grep -aq "SCRIPT ERROR\|Parse Error" "$T/motion3.log"; res $? "clay.sh motion on the demo (exit $rc)"
CLAY_LIMIT=120 $CLAY info --scene res://addons/godot_clay/motion3/motion_stage.tscn --camera demo/camera.json --frames 0 -- motion_spec=res://no_such_file.json > /dev/null 2> "$T/motion3_none.log"; rc=$?
[ $rc = 2 ] && grep -aq "the scene could not start" "$T/motion3_none.log"; res $? "a motion stage that cannot start stops the command (exit $rc, expected 2)"
if bash tools/fetch_cozyclay_ref.sh > /dev/null 2>&1; then
  SETS="${CLAY_MOTION3:-joints hands pose channels take}"; [ "$SETS" = all ] && SETS=""
  # shellcheck disable=SC2086
  bash tests/motion3/run.sh $SETS 2>&1 | grep -a "DONE\|FAIL\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "motion3 against CozyClay 3.3.10"
else
  echo "skipped: CozyClay 3.3.10 could not be fetched (tools/fetch_cozyclay_ref.sh)"
fi

step "2f the stage: things, lamps, cut-outs, scene files, commands"
timeout 120 "$GODOT" --headless --quit-after 3 --path . -s res://tests/stage/test_glow_finish.gd > "$T/glow_finish.log" 2>&1; rc=$?
grep -a "^\[glow_finish\]\|SCRIPT ERROR\|Parse Error" "$T/glow_finish.log"
[ $rc = 0 ] && grep -aq "DONE checks=.* fails=0" "$T/glow_finish.log" && ! grep -aq "SCRIPT ERROR\|Parse Error" "$T/glow_finish.log"; res $? "glow through a change of finish"
if bash tools/fetch_cozyclay_ref.sh > /dev/null 2>&1 && bash tools/fetch_three_ref.sh > /dev/null 2>&1 && bash tools/fetch_csg_ref.sh > /dev/null 2>&1; then
  SETS="${CLAY_STAGE:-things travel words nodes lights coplanar files commands}"; [ "$SETS" = all ] && SETS=""
  # shellcheck disable=SC2086
  bash tests/stage/run.sh $SETS 2>&1 | grep -a "DONE\|FAIL\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "stage against CozyClay 3.3.10"
else
  echo "skipped: CozyClay 3.3.10, its three.js or its CSG packages could not be fetched (tools/fetch_*_ref.sh)"
fi

step "2g shots, cuts and what goes out of a film"
if bash tools/fetch_cozyclay_ref.sh > /dev/null 2>&1 && bash tools/fetch_three_ref.sh > /dev/null 2>&1; then
  SETS="${CLAY_EXPORT:-shots framing formats prompt sheets pixels}"; [ "$SETS" = all ] && SETS=""
  # shellcheck disable=SC2086
  CLAY_WRAP=env bash tests/export/run.sh $SETS 2>&1 | grep -a "DONE\|FAIL\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "shots and export against CozyClay 3.3.10"
else
  echo "skipped: CozyClay 3.3.10 or its three.js could not be fetched (tools/fetch_*_ref.sh)"
fi

step "2h filmed people from the command line"
timeout 100 "$GODOT" --headless --quit-after 3 --path . -s res://tests/motion3/test_filmed.gd -- only=both "keep=$T/cap" > /dev/null 2>&1
CLAY_LIMIT=100 $CLAY perform --capture "$T/cap/both_arms_up.json" --out "$T/cap/takes" --json "$T/perform.json" > /dev/null 2> "$T/perform.log"; rc=$?
[ $rc = 0 ] && [ -s "$T/cap/takes/somebody.take" ] && ! grep -aq "SCRIPT ERROR\|Parse Error" "$T/perform.log"; res $? "clay.sh perform makes a take (exit $rc)"
CLAY_LIMIT=60 $CLAY perform --capture "$T/cap/both_arms_up.json" --out "$T/cap/takes" --who nobody_here > "$T/perform2.json" 2> /dev/null; rc=$?
[ $rc = 2 ] && grep -q '"error"' "$T/perform2.json"; res $? "clay.sh perform refuses with a reason (exit $rc, expected 2)"

step "2i rigging against Blender"
if [ -n "${CLAY_RIG-posing layers command}" ] && command -v "${BLENDER:-blender}" > /dev/null 2>&1; then
  SETS="${CLAY_RIG:-posing layers command}"; [ "$SETS" = all ] && SETS=""
  # shellcheck disable=SC2086
  bash tests/rig/run.sh $SETS 2>&1 | grep -a "DONE\|FAIL\|SCRIPT ERROR\|Parse Error"; res "${PIPESTATUS[0]}" "rig against Blender"
else
  echo "skipped: no Blender (BLENDER=...), or no set asked for (CLAY_RIG)"
fi

step "3 CLI info (headless)"
CLAY_LIMIT=120 $CLAY info --scene res://demo/demo.tscn --camera demo/camera.json --frames keys --json "$T/info.json" > /dev/null 2> "$T/info.log"; rc=$?
node -e '
const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const bad = [];
if (r.frames.length !== 6) bad.push("frames " + r.frames.length);
if (r.blocks.length !== 3 || !r.blocks.every((b) => b.ok)) bad.push("blocks");
for (const f of r.frames) for (const k of ["pos", "aim", "yaw", "pitch", "roll", "mm", "fov", "subjects"]) if (f[k] === undefined) bad.push(`f${f.f} has no ${k}`);
const f0 = r.frames[0], f95 = r.frames.find((f) => f.f === 95);
if (Math.abs(f0.pos[0] - 2.5) > 1e-4 || f0.mm !== 28 || Math.abs(f0.fov - 39.761) > 2e-3) bad.push("f0 is not key A");
if (Math.abs(f95.pos[2] - 1.7) > 1e-4 || f95.mm !== 50 || f95.roll !== 3) bad.push("f95 is not key B");
if (!r.frames.every((f) => f.authored)) bad.push("authored");
if (!f0.subjects.hero.in_frame || Math.abs(f0.subjects.hero.screen[0] - 0.5) > 2e-3) bad.push("hero is not centred at f0");
console.log(bad.length ? "bad: " + bad.join("; ") : `info: ${r.frames.length} frames, ${r.blocks.length} blocks ok, f0 ${JSON.stringify(f0.pos)} ${f0.mm} mm fov ${f0.fov}`);
process.exit(bad.length ? 1 : 0);' "$T/info.json"; rc2=$?
[ $rc = 0 ] && [ $rc2 = 0 ]; res $? "cli info (exit $rc)"
printf '[{"from": 0, "to": 10, "mode": "follow", "who": "ghost"}]\n' > "$T/broken.json"
CLAY_LIMIT=120 $CLAY info --scene res://demo/demo.tscn --camera "$T/broken.json" > "$T/broken_report.json" 2> /dev/null; rc=$?
[ $rc = 3 ] && grep -q '"ok": false' "$T/broken_report.json"; res $? "cli info reports an unusable block (exit $rc, expected 3)"

if [ -n "${CLAY_SHEETS:-}" ]; then
  step "4 real sheets through the splice ($CLAY_SHEETS)"
  mkdir -p "$T/sheets/a" "$T/sheets/orig"
  n=0; for f in "$CLAY_SHEETS"/*.json; do n=$((n + 1)); cp "$f" "$T/sheets/a/sheet_$n.json"; cp "$f" "$T/sheets/orig/sheet_$n.json"; done
  IO() { timeout 120 "$GODOT" --headless --path . -s res://tests/test_io.gd -- dir="$T/sheets/a" mode="$1" 2>&1 | grep -a "^\[io\]"; }
  IO add; mkdir -p "$T/sheets/once"; cp "$T"/sheets/a/sheet_*.json "$T/sheets/once/"; IO add
  same=0; for f in "$T"/sheets/once/*.json; do cmp -s "$f" "$T/sheets/a/$(basename "$f")" && same=$((same + 1)); done
  IO remove
  back=0; for f in "$T"/sheets/orig/*.json; do cmp -s "$f" "$T/sheets/a/$(basename "$f")" && back=$((back + 1)); done
  echo "sheets: $n, second add identical: $same, back to the original bytes after remove: $back"
  [ "$n" -gt 0 ] && [ "$same" = "$n" ] && [ "$back" = "$n" ]; res $? "splice on $n real sheets"
fi

if [ "${1:-}" = "--no-gpu" ]; then echo; echo "(window tests skipped)"; echo "FAILS=$FAILS"; exit $((FAILS > 0)); fi

step "the scene tools for agents"
python tests/test_mcp.py 2>&1 | tail -12; res "${PIPESTATUS[0]}" "test_mcp"

step "5 CLI stills"
$CLAY stills --scene res://demo/demo.tscn --camera demo/camera.json --frames 0,48,95,130,205 --size 1280x720 --out "$T/stills" --json "$T/stills.json" > /dev/null 2> "$T/stills.log"; rc=$?
$CLAY stills --scene res://demo/demo.tscn --camera demo/camera.json --frames 130 --size 1280x720 --out "$T/stills_alone" > /dev/null 2> "$T/stills_alone.log"; rc2=$?
n=$(ls "$T"/stills/demo_f*.png 2>/dev/null | wc -l)
node -e '
const fs = require("fs"), d = process.argv[1];
const png = (p) => { const b = fs.readFileSync(p); return { w: b.readUInt32BE(16), h: b.readUInt32BE(20), size: b.length }; };
const r = JSON.parse(fs.readFileSync(d + "/stills.json", "utf8"));
let bad = 0;
for (const f of r.frames) { const i = png(f.png); console.log(`f${f.f}: ${i.w}x${i.h} ${i.size} bytes  ${f.mode} ${f.mm} mm`); if (i.w !== 1280 || i.h !== 720 || i.size < 20000) bad += 1; }
const a = fs.readFileSync(d + "/stills/demo_f0130.png"), b = fs.readFileSync(d + "/stills_alone/demo_f0130.png");
console.log("f130 alone vs among others:", a.equals(b) ? "identical bytes" : "DIFFERENT");
process.exit(bad || !a.equals(b) ? 1 : 0);' "$T"; rc3=$?
[ $rc = 0 ] && [ $rc2 = 0 ] && [ "$n" = 5 ] && [ $rc3 = 0 ]; res $? "cli stills ($n PNGs, exit $rc / $rc2)"

# a body of another size, its take read from a file by a second Godot: the figure and the camera are there (an empty picture has 5 kB), and it moves
node -e 'const fs = require("fs"), r = JSON.parse(fs.readFileSync("demo/motion3_demo.json", "utf8")); fs.writeFileSync(process.argv[1], JSON.stringify({ ...r, size: 1.5 }));' "$T/motion3_big.json"
CLAY_LIMIT=120 $CLAY motion --spec "$T/motion3_big.json" --figure man --frames 0,60,200 --out "$T/motion3_stills" > /dev/null 2> "$T/motion3_stills.log"; rc=$?
node -e '
const fs = require("fs"), d = process.argv[1], p = fs.existsSync(d) ? fs.readdirSync(d).filter((f) => f.endsWith(".png")).map((f) => fs.readFileSync(d + "/" + f)) : [];
console.log(`motion stills: ${p.map((b) => b.length + " bytes").join(", ")}`);
process.exit(p.length === 3 && p.every((b) => b.length > 20000) && !p[0].equals(p[1]) && !p[1].equals(p[2]) ? 0 : 1);' "$T/motion3_stills"; rc2=$?
[ $rc = 0 ] && [ $rc2 = 0 ]; res $? "clay.sh motion --out at size 1.5 (exit $rc)"

step "5b CLI batch: many shots, one launch"
mkdir -p "$T/probe"
printf '[{"from": 0, "to": 10, "mode": "keys", "keys": [{"f": 0, "pos": [3, 2, 4], "aim": [0, 0.5, 0], "mm": 35}, {"f": 9, "pos": [3, 2, 4], "aim": [0, 0.5, 0], "mm": 35}]}]
' > "$T/probe_cam.json"
TW="$(cd "$T" && (pwd -W 2>/dev/null || pwd))"
cat > "$T/jobs.json" <<JOBS
[{"scene": "res://demo/demo.tscn", "camera": "demo/camera.json", "frames": "130", "size": "1280x720", "out": "$TW/batch_a"},
 {"scene": "res://tests/nope.tscn", "camera": "demo/camera.json", "frames": "0", "out": "$TW/batch_bad"},
 {"scene": "res://tests/batch_probe.tscn", "camera": "$TW/probe_cam.json", "frames": "0", "size": "320x180", "out": "$TW/batch_p1", "extra": {"probe": "one", "probe_out": "$TW/probe"}},
 {"scene": "res://tests/batch_probe.tscn", "camera": "$TW/probe_cam.json", "frames": "0", "size": "320x180", "out": "$TW/batch_p2", "extra": {"probe": "two", "probe_out": "$TW/probe"}},
 {"scene": "res://demo/demo.tscn", "camera": "demo/camera.json", "frames": "130", "size": "1280x720", "out": "$TW/batch_c"}]
JOBS
$CLAY batch --batch "$T/jobs.json" --json "$T/batch.json" > /dev/null 2> "$T/batch.log"; rc=$?
node -e '
const fs = require("fs"), d = process.argv[1];
const r = JSON.parse(fs.readFileSync(d + "/batch.json", "utf8"));
const bad = [];
const ok = r.jobs.map((j) => j.ok);
if (r.jobs.length !== 5 || r.failed !== 1 || JSON.stringify(ok) !== "[true,false,true,true,true]") bad.push("job results " + JSON.stringify(ok));
if (!r.jobs[1].error) bad.push("failed job has no error");
const rd = (p) => { try { return fs.readFileSync(d + "/" + p); } catch (e) { return null; } };
const alone = rd("stills_alone/demo_f0130.png");
for (const p of ["batch_a", "batch_c"]) { const b = rd(p + "/demo_f0130.png"); if (!b || !b.equals(alone)) bad.push(p + " differs from a single launch"); }
for (const [t, o] of [["one", "p1"], ["two", "p2"]]) {
  const x = rd("probe/probe_" + t + ".txt"); if (!x || !x.toString().includes("probe=" + t) || x.toString().includes("probe=" + (t === "one" ? "two" : "one"))) bad.push("job args of " + t);
  if (!rd("batch_" + o + "/batch_probe_f0000.png")) bad.push("no still of " + o);
}
console.log(bad.length ? "bad: " + bad.join("; ") : "batch: 5 jobs (1 bad scene skipped), stills identical to single launches, per-job args reached the scene");
process.exit(bad.length ? 1 : 0);' "$T"; rc2=$?
[ $rc = 3 ] || [ $rc = 2 ]; rc3=$?
[ $rc2 = 0 ] && [ $rc3 = 0 ]; res $? "cli batch (exit $rc, expected 2)"

step "6 camera tool, scripted"
printf '{\n  "note": "godot_clay 테스트, 다른 내용은 그대로",\n  "n": 1199\n}\n' > "$T/demo_cam.json"
CLAY_OFFSCREEN=1 CLAY_LIMIT=180 $CLAY tool --scene res://demo/demo.tscn --camera "$T/demo_cam.json" --out "$T/tool_demo" -- clay_test=demo clay_win=1600x900 2> "$T/tool_demo.log" | grep -a "camtest\]\|SCRIPT ERROR\|camtool\] FAILED"; res "${PIPESTATUS[0]}" "tool: demo"
grep -q '"n": 1199' "$T/demo_cam.json" && grep -q '"camera"' "$T/demo_cam.json"; res $? "tool: the saved file kept its other members as text"
CLAY_OFFSCREEN=1 CLAY_LIMIT=180 $CLAY tool --scene res://demo/demo.tscn --camera "$T/follow_cam.json" --out "$T/tool_follow" -- clay_test=follow clay_win=1600x900 2> "$T/tool_follow.log" | grep -a "camtest\]\|SCRIPT ERROR\|camtool\] FAILED"; res "${PIPESTATUS[0]}" "tool: follow"
cp demo/camera.json "$T/smoke_cam.json"
CLAY_OFFSCREEN=1 CLAY_LIMIT=180 $CLAY tool --scene res://demo/demo.tscn --camera "$T/smoke_cam.json" --out "$T/tool_smoke" -- clay_test=smoke clay_win=1600x900 2> "$T/tool_smoke.log" | grep -a "camtest\]\|SCRIPT ERROR\|camtool\] FAILED"; res "${PIPESTATUS[0]}" "tool: smoke"
# the rail the tool saved, read back by the CLI
CLAY_LIMIT=120 $CLAY info --scene res://demo/demo.tscn --camera "$T/demo_cam.json" --frames blocks > "$T/tool_demo_info.json" 2> /dev/null; res $? "cli info reads what the tool saved"


step "7 the look"
$CLAY stills --scene res://demo/demo.tscn --camera demo/camera.json --frames 48 --size 1280x720 --look clay --out "$T/look" --json "$T/look.json" > /dev/null 2> "$T/look.log"; rc=$?
$CLAY stills --scene res://demo/look_demo.tscn --camera demo/look_camera.json --frames 0 --size 1280x720 --out "$T/look" > /dev/null 2>> "$T/look.log"; rc2=$?
node -e '
const fs = require("fs"), d = process.argv[1];
const r = JSON.parse(fs.readFileSync(d + "/look.json", "utf8"));
const a = fs.readFileSync(d + "/look/demo_f0048.png"), plain = fs.readFileSync(d + "/stills/demo_f0048.png"), demo = fs.statSync(d + "/look/look_demo_f0000.png").size;
const bad = [];
if (!r.look || r.look.preset !== "studio") bad.push("the report does not name the look");
if (a.equals(plain)) bad.push("--look changed nothing");
if (demo < 100000) bad.push("look demo still is " + demo + " bytes");
console.log(bad.length ? "bad: " + bad.join("; ") : `look: demo f48 with --look clay ${a.length} bytes (plain ${plain.length}), look_demo f0 ${demo} bytes`);
process.exit(bad.length ? 1 : 0);' "$T"; rc3=$?
[ $rc = 0 ] && [ $rc2 = 0 ] && [ $rc3 = 0 ] && ! grep -aq "SCRIPT ERROR\|Parse Error" "$T/look.log"; res $? "look stills (exit $rc / $rc2)"
REF=out/look_compare/cozyclay
if ls $REF/*.png > /dev/null 2>&1 && python -c "import PIL, numpy" 2> /dev/null; then
  # shellcheck disable=SC2086
  for spec in presets staged; do
    ${CLAY_WRAP:-} timeout 200 "$GODOT" ${CLAY_DRIVER:+--rendering-driver $CLAY_DRIVER} --position -32000,-32000 --path . res://tools/look_compare/compare.tscn -- spec=tools/look_compare/$spec.json out="$T/look_godot" 2>&1 | grep -a "SCRIPT ERROR\|Parse Error"
  done
  python tools/look_compare/pair.py $REF "$T/look_godot" "$T/look_pairs" > "$T/look_pairs.txt"
  # the frames CozyClay drew with its occlusion pass on (day, golden) are allowed more: that pass is not ported
  awk '{ n += 1; lim = ($1 == "staged_day" || $1 == "staged_golden") ? 4.0 : 2.0; if ($3 > lim) { bad += 1; print "over " lim ": " $0 } if ($3 > worst) { worst = $3; who = $1 } }
    END { print n " shots compared with CozyClay frames, worst mean difference " worst " / 255 (" who ")"; exit (bad > 0 || n == 0) }' "$T/look_pairs.txt"; res $? "look against CozyClay frames"
else
  echo "skipped: no CozyClay frames in $REF (or no python with PIL + numpy)"
fi

step "8 motion stills"
if [ -f "$COZYCLAY/dist/models/y-bot-tpose.fbx" ]; then
  $CLAY stills --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 40,190,250,340,430 --size 960x540 --out "$T/motion" > /dev/null 2> "$T/motion.log"; rc=$?
  $CLAY stills --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 340 --size 960x540 --out "$T/motion_alone" > /dev/null 2>> "$T/motion.log"; rc2=$?
  n=$(ls "$T"/motion/motion_demo_f*.png 2>/dev/null | wc -l)
  cmp -s "$T/motion/motion_demo_f0340.png" "$T/motion_alone/motion_demo_f0340.png"; same=$?
  echo "motion stills: $n PNGs, f340 alone vs among others: $([ $same = 0 ] && echo identical bytes || echo DIFFERENT)"
  [ $rc = 0 ] && [ $rc2 = 0 ] && [ "$n" = 5 ] && [ $same = 0 ] && ! grep -aq "SCRIPT ERROR\|Parse Error" "$T/motion.log"; res $? "motion stills (exit $rc / $rc2)"
else
  echo "skipped: the mannequin file is not there"
fi
echo; echo "FAILS=$FAILS"
exit $((FAILS > 0))
