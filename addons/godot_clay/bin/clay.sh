#!/usr/bin/env bash
# addons/godot_clay/bin/clay.sh — godot_clay from the command line (for agents and scripts). License: AGPL-3.0-or-later.
#
#   clay.sh info   --scene res://x.tscn --camera cam.json [--frames SPEC]              framing per frame as JSON (headless, no GPU)
#   clay.sh stills --scene res://x.tscn --camera cam.json [--frames SPEC] --out DIR    the same JSON + one PNG per frame
#   clay.sh batch  --batch jobs.json [--size WxH] [--look NAME]                         many shots' stills in ONE Godot launch
#   clay.sh tool   --scene res://x.tscn --camera cam.json                              the interactive camera tool (a window)
#   clay.sh motion --spec shot.json [--take FILE] [--out DIR]                           compile a motion spec: QA as JSON (headless); with --out also stills
#   clay.sh rig build|bind|check|export --sheet hero.json [--out FILE]                  a character's bones, skin and moves (headless, no GPU)
#   clay.sh stage  --scene shot.json [--do do.json] [--at 0,48] [--out still.png]       a CozyClay scene file: changed by commands, written back, drawn, reported
#   clay.sh perform --capture cap.json --out DIR [--who a,b] [--shots 1,3] [--people FILE]   people filmed and measured (docs/acting.md): one take a person (headless)
#
# Options
#   --project DIR     the Godot project (default: the project this addon is installed in)
#   --scene PATH      res:// path of the scene to load
#   --camera FILE     camera blocks: a JSON array, or an object with "camera": [...]  (the tool saves into this file)
#   --frames SPEC     "0,48,95" | "0..95" | "0..95:12" | blocks (default: first / middle / last of every block) | keys | all
#   --out DIR         stills: where the PNGs go (<prefix>_f0048.png)        --prefix NAME   default: the scene's name
#   --size WxH        picture size (default 1920x1080)
#   --json FILE       also keep the report in this file
#   --look NAME       stills: draw the scene in CozyClay's look (off by default). clay | studio | day | overcast | golden |
#                     dusk | night | interior | stage        --theme light|dark   (the studio look's backdrop, default light)
#   --anim NAME       scenes without clay_apply(): the animation to seek
#   --first F --last F   frame range when the scene gives none
#   --driver NAME     rendering driver for stills / tool (default: $CLAY_DRIVER, else Godot's own choice)
#   --batch FILE      batch: a JSON list of jobs {scene, camera, frames, out, prefix, size, look, theme, extra:{key:value}}; options given
#                     on the command line are the defaults of every job; "extra" are the scene's own `key=value` args (e.g. motion_sheet)
#   motion:           --spec FILE  {spec, scene, model, size, placement, probes} or the bare spec (motion3/clay_motion3.gd)   --take FILE  keep the take,
#                     as one to install: mended by itself (2 rounds for a new file, 1 for one that is there), keys that say nothing new left out ("thin": false in the request keeps all)
#                     --repair N    try the patches QA offers for up to N rounds (1..8), keep what makes the motion better; the mended spec is `repaired`
#                     in the report, what was tried is `repair`; with --take the mended motion is the one that is kept
#                     --figure NAME cube | block | box | capsule | stick | man | woman | x-bot | y-bot   --view DEG  camera, degrees round the figure
#                     (--frames default: nine, evenly spread; --size, --look, --camera, --json as above)
#   --sheet FILE      rig: bones, skin, weights, limits, rules and moves of a character (addons/godot_clay/rig/sheet.gd says what goes in). build: the
#                     bones to --out x.json | x.glb | x.tscn; bind: with the skin; export: with the moves; check: numbers of every move, no file
#   stage:            --scene FILE  a CozyClay scenes document, a .cclayproject or {objects, stage, camera, files} (cli/stage_cli.gd)   --do FILE  commands: [{"do": "object.add", "args": {..}}, ..]
#                     --save FILE   where the changed scene goes (default: back into --scene; none: nowhere)   --at F[,F..]  frames of --out (default 0)   --finish toon   (--size, --theme, --camera, --json as above)
#   perform:          --people FILE  what you know better of somebody: {"anna": {"height": 1.62, "seat": null, "skirt": true}}   (--json as above; exit code 2 with the reason in the report when nothing could be made)
#   -- ARGS...        passed on to the project as they are (after Godot's `--`)
# Output: the report (JSON) on stdout, Godot's own messages on stderr. Exit code 0 ok, 2 bad input, 3 a block is not usable, 124 the time limit was over.
#
# Environment (may also be set in <project>/.clay.env, a shell file that is not committed):
#   GODOT         the Godot 4 binary (default: godot). On Windows use the *_console.exe build.
#   CLAY_DRIVER   e.g. d3d12 | vulkan | opengl3
#   CLAY_WRAP     a command put in front of every Godot launch that draws: "bash <folder>/tools/gpu_queue.sh" makes them wait in line, one at a time
#   CLAY_LIMIT    seconds before a launch is killed (default 300; the tool: 8 hours)
#   CLAY_SHOW=1   stills: leave the window on screen (default: off screen)
#   COZYCLAY      a CozyClay install: the look's mannequin files (dist/models)      CLAY_ANIM_DIR   the motion clips (default: <project>/assets_src/anim)
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
abspath() { # a path Godot understands (Windows form under Git Bash); res:// and user:// are kept
  case "$1" in res://*|user://*) printf '%s' "$1"; return ;; esac
  local d; d="$(dirname "$1")"
  mkdir -p "$d" 2>/dev/null     # for what is written; what is read is looked for before
  printf '%s/%s' "$(cd "$d" && (pwd -W 2>/dev/null || pwd) || printf '%s' "$d")" "$(basename "$1")"
}
no_report() {
  if [ $rc = 124 ]; then echo "clay.sh $CMD: ended after its time limit (CLAY_LIMIT) without a report. A script error makes Godot wait: see its messages above" >&2
  else echo "clay.sh $CMD: Godot wrote no report (exit code $rc), see its messages above. GODOT=$G must be a Godot 4 program" >&2; fi
  [ $rc = 0 ] && rc=2
}
usage() { sed -n '2,48p' "$0" | sed 's/^# \{0,1\}//'; }
CMD="${1:-}"; [ $# -gt 0 ] && shift
RIG=""; SHEET=""; if [ "$CMD" = rig ]; then RIG="${1:-}"; [ $# -gt 0 ] && shift; fi
PROJECT="$HERE/../../.."; SCENE=""; CAMERA=""; FRAMES=""; OUT=""; SIZE=""; PREFIX=""; JSON=""; ANIM=""; FIRST=""; LAST=""; DRIVER=""; LOOK=""; THEME=""; BATCH=""; SPEC=""; TAKE=""; FIGURE=""; VIEW=""; REPAIR=""; CAPTURE=""; WHO=""; SHOTS=""; PEOPLE=""; DO=""; SAVE=""; AT=""; FINISH=""; EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --project|--scene|--camera|--frames|--out|--size|--prefix|--json|--anim|--first|--last|--driver|--look|--theme|--batch|\
    --spec|--take|--figure|--view|--repair|--sheet|--capture|--who|--shots|--people|--do|--save|--at|--finish)
      [ $# -ge 2 ] && [ "${2#--}" = "$2" ] || { echo "clay.sh: $1 needs a value" >&2; exit 2; }
      o="${1#--}"; printf -v "${o^^}" '%s' "$2"; shift 2 ;;     # --scene x: SCENE=x
    --) shift; EXTRA=("$@"); break ;;
    -h|--help) usage; exit 0 ;;
    *) echo "clay.sh: unknown option $1" >&2; exit 2 ;;
  esac
done
case "$CMD" in info|stills|tool|batch|motion|rig|stage|perform) ;; -h|--help|help|"") usage; exit 0 ;; *) echo "clay.sh: unknown command $CMD (info | stills | batch | tool | motion | rig | stage | perform)" >&2; exit 2 ;; esac
[ -d "$PROJECT" ] || { echo "clay.sh: no such project folder: $PROJECT" >&2; exit 2; }
PROJECT="$(cd "$PROJECT" && (pwd -W 2>/dev/null || pwd))"
[ -f "$PROJECT/project.godot" ] || { echo "clay.sh: $PROJECT is not a Godot project (no project.godot)" >&2; exit 2; }
# shellcheck disable=SC1091
[ -f "$PROJECT/.clay.env" ] && . "$PROJECT/.clay.env"
# what the scenes themselves read: where the mannequin files and the downloaded clips are
[ -n "${COZYCLAY:-}" ] && export COZYCLAY
[ -n "${CLAY_ANIM_DIR:-}" ] && export CLAY_ANIM_DIR
G="${GODOT:-godot}"
command -v "$G" > /dev/null 2>&1 || { echo "clay.sh: there is no Godot at '$G'. Write the path of your Godot 4 program into $PROJECT/.clay.env, in the line of GODOT (clay.env.example shows it)" >&2; exit 2; }
DRIVER="${DRIVER:-${CLAY_DRIVER:-}}"
case "$CMD:$CAMERA" in tool:*|batch:*|*:|*:res://*|*:user://*) ;; *) [ -f "$CAMERA" ] || { echo "clay.sh $CMD: no such file: $CAMERA (looked for from $PWD)" >&2; exit 2; } ;; esac     # the tool may start a new one
if [ "$CMD" = motion ]; then
  [ -n "$SPEC" ] || { echo "clay.sh motion: --spec shot.json is required" >&2; exit 2; }
  case "$SPEC" in res://*|user://*) ;; *) [ -f "$SPEC" ] || { echo "clay.sh motion: no such file: $SPEC" >&2; exit 2; } ;; esac
  SPEC="$(abspath "$SPEC")"; JOB="$(abspath "${TMPDIR:-/tmp}/clay_motion_$$")"
  REPORT="$JOB.json"; [ -n "$JSON" ] && REPORT="$(abspath "$JSON")"; KEEP="$JOB.take"; [ -n "$TAKE" ] && KEEP="$(abspath "$TAKE")"; rm -f "$REPORT"
  timeout "${CLAY_LIMIT:-300}" "$G" --headless --path "$PROJECT" -s res://addons/godot_clay/cli/motion_cli.gd -- "motion_spec=$SPEC" "motion_json=$REPORT" "motion_take=$KEEP" ${TAKE:+"motion_install=1"} ${REPAIR:+"motion_repair=$REPAIR"} >&2; rc=$?
  [ -f "$REPORT" ] || { no_report; exit $rc; }
  cat "$REPORT"
  if [ $rc = 0 ] && [ -n "$OUT" ]; then
    N="$(sed -n 's/^  "frames": \([0-9]*\).*/\1/p' "$REPORT" | head -1)"; N="${N:-1}"
    [ -n "$FRAMES" ] || FRAMES="$(for i in 0 1 2 3 4 5 6 7 8; do echo $(((N - 1) * i / 8)); done | sort -nu | paste -sd,)"
    [ -n "$CAMERA" ] || { CAMERA="$JOB.cam.json"; echo '{"camera": []}' > "$CAMERA"; }
    A=(--project "$PROJECT" --scene res://addons/godot_clay/motion3/motion_stage.tscn --camera "$CAMERA" --frames "$FRAMES" --out "$OUT" --prefix "${PREFIX:-$(basename "${SPEC%.*}")}" --size "${SIZE:-960x960}" --json "$JOB.stills.json")
    [ -n "$LOOK" ] && A+=(--look "$LOOK"); [ -n "$DRIVER" ] && A+=(--driver "$DRIVER")
    bash "$HERE/clay.sh" stills "${A[@]}" -- "motion_spec=$SPEC" "motion_take=$KEEP" ${FIGURE:+"motion_look=$FIGURE"} ${VIEW:+"motion_view=$VIEW"} "${EXTRA[@]}" > /dev/null; rc=$?
  fi
  rm -f "$JOB".*; exit $rc
fi
if [ "$CMD" = rig ]; then
  case "$RIG" in build|bind|check|export) ;; *) echo "clay.sh rig: build | bind | check | export" >&2; exit 2 ;; esac
  [ -f "$SHEET" ] || { echo "clay.sh rig: --sheet FILE is required${SHEET:+, there is no $SHEET}" >&2; exit 2; }
  if [ -n "$JSON" ]; then REPORT="$(abspath "$JSON")"; else REPORT="$(abspath "${TMPDIR:-/tmp}/clay_report_$$.json")"; fi
  A=("rig=$RIG" "sheet=$(abspath "$SHEET")" "json=$REPORT"); [ -n "$OUT" ] && A+=("out=$(abspath "$OUT")"); rm -f "$REPORT"
  timeout "${CLAY_LIMIT:-300}" "$G" --headless --path "$PROJECT" -s res://addons/godot_clay/rig/cli.gd -- "${A[@]}" "${EXTRA[@]}" >&2
  rc=$?
  if [ -f "$REPORT" ]; then cat "$REPORT"; else no_report; fi
  [ -z "$JSON" ] && rm -f "$REPORT"
  exit $rc
fi
if [ "$CMD" = perform ]; then
  [ -f "$CAPTURE" ] || { echo "clay.sh perform: --capture FILE is required${CAPTURE:+, there is no $CAPTURE}" >&2; exit 2; }
  [ -n "$OUT" ] || { echo "clay.sh perform: --out DIR is required" >&2; exit 2; }
  [ -z "$PEOPLE" ] || [ -f "$PEOPLE" ] || { echo "clay.sh perform: no such file: $PEOPLE" >&2; exit 2; }
  if [ -n "$JSON" ]; then REPORT="$(abspath "$JSON")"; else REPORT="$(abspath "${TMPDIR:-/tmp}/clay_perform_$$.json")"; fi
  [ "$(abspath "$CAPTURE")" = "$REPORT" ] && { echo "clay.sh perform: --json would write over the capture ($CAPTURE)" >&2; exit 2; }
  A=("perform_capture=$(abspath "$CAPTURE")" "perform_out=$(abspath "$OUT")" "perform_json=$REPORT"); [ -n "$WHO" ] && A+=("perform_who=$WHO"); [ -n "$SHOTS" ] && A+=("perform_shots=$SHOTS"); [ -n "$PEOPLE" ] && A+=("perform_people=$(abspath "$PEOPLE")"); rm -f "$REPORT"
  timeout "${CLAY_LIMIT:-600}" "$G" --headless --path "$PROJECT" -s res://addons/godot_clay/cli/perform_cli.gd -- "${A[@]}" "${EXTRA[@]}" >&2; rc=$?
  if [ -f "$REPORT" ]; then cat "$REPORT"; else no_report; fi
  [ -z "$JSON" ] && rm -f "$REPORT"; exit $rc
fi
if [ "$CMD" = stage ]; then
  [ -n "$SCENE" ] || { echo "clay.sh stage: --scene FILE is required" >&2; exit 2; }
  for f in "$SCENE" "$DO" "$CAMERA"; do case "$f" in ""|res://*|user://*) ;; *) [ -f "$f" ] || { echo "clay.sh stage: no such file: $f" >&2; exit 2; } ;; esac; done
  REPORT="$(abspath "${TMPDIR:-/tmp}/clay_stage_$$.json")"; [ -n "$JSON" ] && REPORT="$(abspath "$JSON")"
  [ -n "$DO" ] && [ "$(abspath "$DO")" = "$REPORT" ] && { echo "clay.sh stage: --json would write over the commands ($DO)" >&2; exit 2; }
  rm -f "$REPORT"; A=("stage_scene=$(abspath "$SCENE")" "stage_json=$REPORT"); L=(--headless); W=()
  [ -n "$DO" ] && A+=("stage_do=$(abspath "$DO")"); [ -n "$CAMERA" ] && A+=("stage_camera=$(abspath "$CAMERA")"); [ "$SAVE" = none ] && A+=(stage_save=none); [ -n "$SAVE" ] && [ "$SAVE" != none ] && A+=("stage_save=$(abspath "$SAVE")")
  if [ -n "$OUT" ]; then
    A+=("stage_out=$(abspath "$OUT")" "stage_at=${AT:-${FRAMES:-0}}"); L=(--position -32000,-32000); [ "${CLAY_SHOW:-0}" = 1 ] && L=(); [ -n "$DRIVER" ] && L+=(--rendering-driver "$DRIVER")
    [ -n "$SIZE" ] && A+=("stage_size=$SIZE"); [ -n "$THEME" ] && A+=("stage_theme=$THEME"); [ -n "$FINISH" ] && A+=("stage_finish=$FINISH"); [ -n "${CLAY_WRAP:-}" ] && read -r -a W <<< "$CLAY_WRAP"
  fi
  "${W[@]}" timeout "${CLAY_LIMIT:-300}" "$G" "${L[@]}" --path "$PROJECT" -s res://addons/godot_clay/cli/stage_cli.gd -- "${A[@]}" "${EXTRA[@]}" >&2; rc=$?
  if [ -f "$REPORT" ]; then cat "$REPORT"; else no_report; fi
  [ -z "$JSON" ] && rm -f "$REPORT"; exit $rc
fi
if [ "$CMD" = batch ]; then
  [ -n "$BATCH" ] || { echo "clay.sh batch: --batch jobs.json is required" >&2; exit 2; }
  [ -f "$BATCH" ] || { echo "clay.sh batch: no such file: $BATCH" >&2; exit 2; }
  SCENE="${SCENE:-batch}"; CAMERA="${CAMERA:-batch}"
fi
[ -n "$SCENE" ] && [ -n "$CAMERA" ] || { echo "clay.sh: --scene and --camera are required" >&2; exit 2; }
A=()
if [ "$CMD" = batch ]; then A+=("clay_batch=$(abspath "$BATCH")"); else A=("clay_scene=$SCENE" "clay_camera=$(abspath "$CAMERA")"); fi
[ -n "$ANIM" ] && A+=("clay_anim=$ANIM")
[ -n "$FIRST" ] && A+=("clay_first=$FIRST")
[ -n "$LAST" ] && A+=("clay_last=$LAST")
[ -n "$SIZE" ] && A+=("clay_size=$SIZE")
[ -n "$LOOK" ] && A+=("clay_look=$LOOK")
[ -n "$THEME" ] && A+=("clay_theme=$THEME")
DRV=(); [ -n "$DRIVER" ] && DRV=(--rendering-driver "$DRIVER")
WRAP=(); [ -n "${CLAY_WRAP:-}" ] && read -r -a WRAP <<< "$CLAY_WRAP"

if [ "$CMD" = tool ]; then
  [ -n "$OUT" ] && A+=("clay_out=$(abspath "$OUT/x" | sed 's#/x$##')")
  POS=(); [ "${CLAY_OFFSCREEN:-0}" = 1 ] && { POS=(--position -32000,-32000); A+=("clay_offscreen=1"); }
  LOG="$(abspath "${TMPDIR:-/tmp}/clay_tool_$$.log")"
  export GPU_LIMIT="${GPU_LIMIT:-${CLAY_LIMIT:-28800}}"     # tools/gpu_queue.sh ends what draws for 5 minutes, but here somebody works in the window
  "${WRAP[@]}" timeout "${CLAY_LIMIT:-28800}" "$G" "${DRV[@]}" "${POS[@]}" --log-file "$LOG" --path "$PROJECT" res://addons/godot_clay/tool/camtool.tscn -- "${A[@]}" "clay_log=$LOG" "${EXTRA[@]}" >&2
  rc=$?
  grep -a "\[camtool\]\|\[camtest\]\|SCRIPT ERROR\|Parse Error" "$LOG" 2>/dev/null | tail -80
  rm -f "$LOG"
  exit $rc
fi

[ -n "$FRAMES" ] && A+=("clay_frames=$FRAMES")
[ -n "$PREFIX" ] && A+=("clay_prefix=$PREFIX")
if [ -n "$JSON" ]; then REPORT="$(abspath "$JSON")"; else REPORT="$(abspath "${TMPDIR:-/tmp}/clay_report_$$.json")"; fi
A+=("clay_json=$REPORT")
rm -f "$REPORT"
if [ "$CMD" = info ]; then
  timeout "${CLAY_LIMIT:-300}" "$G" --headless --path "$PROJECT" res://addons/godot_clay/cli/clay_cli.tscn -- "${A[@]}" "${EXTRA[@]}" >&2
  rc=$?
else
  if [ "$CMD" = batch ]; then
    [ -n "$OUT" ] && { mkdir -p "$OUT"; A+=("clay_out=$(cd "$OUT" && (pwd -W 2>/dev/null || pwd))"); }   # the default of jobs without their own out
  else
    [ -n "$OUT" ] || { echo "clay.sh stills: --out DIR is required" >&2; exit 2; }
    mkdir -p "$OUT"
    A+=("clay_out=$(cd "$OUT" && (pwd -W 2>/dev/null || pwd))")
  fi
  POS=(--position -32000,-32000); [ "${CLAY_SHOW:-0}" = 1 ] && POS=()
  "${WRAP[@]}" timeout "${CLAY_LIMIT:-300}" "$G" "${DRV[@]}" "${POS[@]}" --path "$PROJECT" res://addons/godot_clay/cli/clay_cli.tscn -- "${A[@]}" "${EXTRA[@]}" >&2
  rc=$?
fi
if [ -f "$REPORT" ]; then cat "$REPORT"; else no_report; fi
[ -z "$JSON" ] && rm -f "$REPORT"
exit $rc
