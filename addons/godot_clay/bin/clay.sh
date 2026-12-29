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
#   clay.sh edit   --scene shot.json [--op FILE] [--session FILE] [--at F]              live scene editor window (or headless session operation with --op)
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
#   edit:             --scene FILE  open the persistent live scene editor window (addons/godot_clay/edit/live_editor.tscn); with --op FILE|status|undo|redo runs a headless session op
#                     --session FILE  optional editor recovery/journal sidecar (default: <scene>.clay_edit.json)   (--at, --size, --theme, --finish, --json as above)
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
#   CLAY_GPU    auto (default) | 0: what the graphics card and the processor can both do (packing a film) is done by the card when it can; 0: always by the processor
#   CLAY_PICTURES png (default) | webp: pictures whose names are made here. Both keep every pixel; PNG is written fastest, WebP is up to a third smaller
#   CLAY_STAY     seconds Godot stays open for the next command (default 600; 0: a new one for every command); see stay.sh
#   COZYCLAY      a CozyClay install: the look's mannequin files (dist/models)      CLAY_ANIM_DIR   the motion clips (default: <project>/assets_src/anim)
set -uo pipefail
case "$0" in */*) HERE="${0%/*}" ;; *) HERE=. ;; esac
. "$HERE/stay.sh"; stay_folder "$HERE"; HERE="$REPLY"     # Godot stays open between two commands
# Every small program started from here costs Git Bash 30 to 60 ms, more than many a job: what follows does without.
abspath() { # REPLY: the same for a file; res:// and user:// are kept
  case "$1" in res://*|user://*) REPLY="$1"; return ;; esac
  local p="$1" d; while [ "${p%/}" != "$p" ] && [ "$p" != / ]; do p="${p%/}"; done
  case "$p" in */*) d="${p%/*}/" ;; *) d=. ;; esac
  [ -d "$d" ] || mkdir -p "$d" 2>/dev/null     # for what is written; what is read is looked for before
  stay_folder "$d"; REPLY="${REPLY%/}/${p##*/}"
}
show() { local all=(); mapfile all < "$1"; printf '%s' "${all[@]}"; }
gone() { local f; for f in "$@"; do if [ -e "$f" ]; then rm -f "$@"; return; fi; done; }
no_report() {
  if [ $rc = 124 ]; then echo "clay.sh $CMD: ended after its time limit (CLAY_LIMIT) without a report. A script error makes Godot wait: see its messages above" >&2
  else echo "clay.sh $CMD: Godot wrote no report (exit code $rc), see its messages above. GODOT=$G must be a Godot 4 program" >&2; fi
  [ $rc = 0 ] && rc=2
}
usage() { sed -n '2,53p' "$0" | sed 's/^# \{0,1\}//'; }
CMD="${1:-}"; [ $# -gt 0 ] && shift
RIG=""; SHEET=""; if [ "$CMD" = rig ]; then RIG="${1:-}"; [ $# -gt 0 ] && shift; fi
PROJECT="$HERE/../../.."; SCENE=""; CAMERA=""; FRAMES=""; OUT=""; SIZE=""; PREFIX=""; JSON=""; ANIM=""; FIRST=""; LAST=""; DRIVER=""; LOOK=""; THEME=""; BATCH=""; SPEC=""; TAKE=""; FIGURE=""; VIEW=""; REPAIR=""; CAPTURE=""; WHO=""; SHOTS=""; PEOPLE=""; DO=""; SAVE=""; AT=""; FINISH=""; OP=""; SESSION=""; EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --project|--scene|--camera|--frames|--out|--size|--prefix|--json|--anim|--first|--last|--driver|--look|--theme|--batch|\
    --spec|--take|--figure|--view|--repair|--sheet|--capture|--who|--shots|--people|--do|--save|--at|--finish|--op|--session)
      [ $# -ge 2 ] && [ "${2#--}" = "$2" ] || { echo "clay.sh: $1 needs a value" >&2; exit 2; }
      o="${1#--}"; printf -v "${o^^}" '%s' "$2"; shift 2 ;;     # --scene x: SCENE=x
    --) shift; EXTRA=("$@"); break ;;
    -h|--help) usage; exit 0 ;;
    *) echo "clay.sh: unknown option $1" >&2; exit 2 ;;
  esac
done
case "$CMD" in info|stills|tool|batch|motion|rig|stage|edit|perform) ;; -h|--help|help|"") usage; exit 0 ;; *) echo "clay.sh: unknown command $CMD (info | stills | batch | tool | motion | rig | stage | edit | perform)" >&2; exit 2 ;; esac
[ -d "$PROJECT" ] || { echo "clay.sh: no such project folder: $PROJECT" >&2; exit 2; }
stay_folder "$PROJECT"; PROJECT="$REPLY"
[ -f "$PROJECT/project.godot" ] || { echo "clay.sh: $PROJECT is not a Godot project (no project.godot)" >&2; exit 2; }
# shellcheck disable=SC1091
[ -f "$PROJECT/.clay.env" ] && . "$PROJECT/.clay.env"
# what the scenes themselves read: where the mannequin files and the downloaded clips are
[ -n "${COZYCLAY:-}" ] && export COZYCLAY
[ -n "${CLAY_ANIM_DIR:-}" ] && export CLAY_ANIM_DIR
[ -n "${CLAY_PICTURES:-}" ] && export CLAY_PICTURES
[ -n "${CLAY_GPU:-}" ] && export CLAY_GPU
G="${GODOT:-godot}"
command -v "$G" > /dev/null 2>&1 || { echo "clay.sh: there is no Godot at '$G'. Write the path of your Godot 4 program into $PROJECT/.clay.env, in the line of GODOT (clay.env.example shows it)" >&2; exit 2; }
DRIVER="${DRIVER:-${CLAY_DRIVER:-}}"
PICTURES="pictures${DRIVER:+-$DRIVER}"; POS=-32000,-32000; [ "${CLAY_SHOW:-0}" = 1 ] && POS=""
RUN=(stay); case "$CMD" in stage|stills|batch) [ -n "${CLAY_WRAP:-}" ] && { read -r -a RUN <<< "$CLAY_WRAP"; RUN+=(bash "$HERE/stay.sh"); } ;; esac
case "$CMD:$CAMERA" in tool:*|batch:*|*:|*:res://*|*:user://*) ;; *) [ -f "$CAMERA" ] || { echo "clay.sh $CMD: no such file: $CAMERA (looked for from $PWD)" >&2; exit 2; } ;; esac     # the tool may start a new one
if [ "$CMD" = motion ]; then
  [ -n "$SPEC" ] || { echo "clay.sh motion: --spec shot.json is required" >&2; exit 2; }
  case "$SPEC" in res://*|user://*) ;; *) [ -f "$SPEC" ] || { echo "clay.sh motion: no such file: $SPEC" >&2; exit 2; } ;; esac
  abspath "$SPEC"; SPEC="$REPLY"; abspath "${TMPDIR:-/tmp}/clay_motion_$$"; JOB="$REPLY"
  REPORT="$JOB.json"; [ -n "$JSON" ] && { abspath "$JSON"; REPORT="$REPLY"; }; KEEP="$JOB.take"; [ -n "$TAKE" ] && { abspath "$TAKE"; KEEP="$REPLY"; }; gone "$REPORT"
  stay "$G" "$PROJECT" "${CLAY_LIMIT:-300}" numbers - res://addons/godot_clay/cli/motion_cli.gd "motion_spec=$SPEC" "motion_json=$REPORT" "motion_take=$KEEP" ${TAKE:+"motion_install=1"} ${REPAIR:+"motion_repair=$REPAIR"} >&2; rc=$?
  [ -f "$REPORT" ] || { no_report; exit $rc; }
  show "$REPORT"
  if [ $rc = 0 ] && [ -n "$OUT" ]; then
    N=1; while IFS= read -r a; do case "$a" in '  "frames": '[0-9]*) a="${a#*: }"; N="${a%%[!0-9]*}"; break ;; esac; done < "$REPORT"
    [ -n "$FRAMES" ] || { a=; for i in 0 1 2 3 4 5 6 7 8; do i=$(((N - 1) * i / 8)); [ "$i" = "$a" ] || FRAMES="$FRAMES${FRAMES:+,}$i"; a=$i; done; }
    a="${SPEC##*/}"; PREFIX="${PREFIX:-${a%.*}}"
    [ -n "$CAMERA" ] || { CAMERA="$JOB.cam.json"; echo '{"camera": []}' > "$CAMERA"; }
    A=(--project "$PROJECT" --scene res://addons/godot_clay/motion3/motion_stage.tscn --camera "$CAMERA" --frames "$FRAMES" --out "$OUT" --prefix "$PREFIX" --size "${SIZE:-960x960}" --json "$JOB.stills.json")
    [ -n "$LOOK" ] && A+=(--look "$LOOK"); [ -n "$DRIVER" ] && A+=(--driver "$DRIVER")
    bash "$HERE/clay.sh" stills "${A[@]}" -- "motion_spec=$SPEC" "motion_take=$KEEP" ${FIGURE:+"motion_look=$FIGURE"} ${VIEW:+"motion_view=$VIEW"} "${EXTRA[@]}" > /dev/null; rc=$?
  fi
  rm -f "$JOB".*; exit $rc
fi
if [ "$CMD" = rig ]; then
  case "$RIG" in build|bind|check|export) ;; *) echo "clay.sh rig: build | bind | check | export" >&2; exit 2 ;; esac
  [ -f "$SHEET" ] || { echo "clay.sh rig: --sheet FILE is required${SHEET:+, there is no $SHEET}" >&2; exit 2; }
  abspath "${JSON:-${TMPDIR:-/tmp}/clay_report_$$.json}"; REPORT="$REPLY"
  abspath "$SHEET"; A=("rig=$RIG" "sheet=$REPLY" "json=$REPORT"); [ -n "$OUT" ] && { abspath "$OUT"; A+=("out=$REPLY"); }; gone "$REPORT"
  stay "$G" "$PROJECT" "${CLAY_LIMIT:-300}" numbers - res://addons/godot_clay/rig/cli.gd "${A[@]}" "${EXTRA[@]}" >&2
  rc=$?
  if [ -f "$REPORT" ]; then show "$REPORT"; else no_report; fi
  [ -z "$JSON" ] && rm -f "$REPORT"
  exit $rc
fi
if [ "$CMD" = perform ]; then
  [ -f "$CAPTURE" ] || { echo "clay.sh perform: --capture FILE is required${CAPTURE:+, there is no $CAPTURE}" >&2; exit 2; }
  [ -n "$OUT" ] || { echo "clay.sh perform: --out DIR is required" >&2; exit 2; }
  [ -z "$PEOPLE" ] || [ -f "$PEOPLE" ] || { echo "clay.sh perform: no such file: $PEOPLE" >&2; exit 2; }
  abspath "${JSON:-${TMPDIR:-/tmp}/clay_perform_$$.json}"; REPORT="$REPLY"; abspath "$CAPTURE"; CAPTURE="$REPLY"; abspath "$OUT"; OUT="$REPLY"
  [ "$CAPTURE" = "$REPORT" ] && { echo "clay.sh perform: --json would write over the capture ($CAPTURE)" >&2; exit 2; }
  A=("perform_capture=$CAPTURE" "perform_out=$OUT" "perform_json=$REPORT"); [ -n "$WHO" ] && A+=("perform_who=$WHO"); [ -n "$SHOTS" ] && A+=("perform_shots=$SHOTS"); [ -n "$PEOPLE" ] && { abspath "$PEOPLE"; A+=("perform_people=$REPLY"); }; gone "$REPORT"
  stay "$G" "$PROJECT" "${CLAY_LIMIT:-600}" numbers - res://addons/godot_clay/cli/perform_cli.gd "${A[@]}" "${EXTRA[@]}" >&2; rc=$?
  if [ -f "$REPORT" ]; then show "$REPORT"; else no_report; fi
  [ -z "$JSON" ] && rm -f "$REPORT"; exit $rc
fi
if [ "$CMD" = edit ]; then
  [ -n "$SCENE" ] || { echo "clay.sh edit: --scene FILE is required" >&2; exit 2; }
  case "$SCENE" in res://*|user://*) ;; *) [ -f "$SCENE" ] || { echo "clay.sh edit: no such file: $SCENE" >&2; exit 2; } ;; esac
  abspath "$SCENE"; A=("edit_scene=$REPLY")
  [ -n "$SESSION" ] && { abspath "$SESSION"; A+=("edit_session=$REPLY"); }
  [ -n "$AT" ] && A+=("edit_at=$AT"); [ -n "$SIZE" ] && A+=("edit_size=$SIZE"); [ -n "$THEME" ] && A+=("edit_theme=$THEME"); [ -n "$FINISH" ] && A+=("edit_finish=$FINISH")
  if [ -n "$OP" ]; then
    abspath "${JSON:-${TMPDIR:-/tmp}/clay_edit_$$.json}"; REPORT="$REPLY"; gone "$REPORT"
    if [ -f "$OP" ]; then abspath "$OP"; A+=("edit_op_file=$REPLY"); else A+=("edit_op=$OP"); fi
    A+=("edit_json=$REPORT")
    stay "$G" "$PROJECT" "${CLAY_LIMIT:-300}" numbers - res://addons/godot_clay/cli/edit_cli.gd "${A[@]}" "${EXTRA[@]}" >&2; rc=$?
    if [ -f "$REPORT" ]; then show "$REPORT"; else no_report; fi
    [ -z "$JSON" ] && rm -f "$REPORT"; exit $rc
  fi
  DRV=(); [ -n "$DRIVER" ] && DRV=(--rendering-driver "$DRIVER")
  WRAP=(); [ -n "${CLAY_WRAP:-}" ] && read -r -a WRAP <<< "$CLAY_WRAP"
  POS_W=(); [ "${CLAY_OFFSCREEN:-0}" = 1 ] && { POS_W=(--position -32000,-32000); A+=("edit_offscreen=1"); }
  [ -n "$OUT" ] && { abspath "$OUT/x"; A+=("edit_out=${REPLY%/x}"); }
  export GPU_LIMIT="${GPU_LIMIT:-${CLAY_LIMIT:-28800}}"
  "${WRAP[@]}" timeout "${CLAY_LIMIT:-28800}" "$G" "${DRV[@]}" "${POS_W[@]}" --path "$PROJECT" res://addons/godot_clay/edit/live_editor.tscn -- "${A[@]}" "${EXTRA[@]}" >&2
  exit $?
fi
if [ "$CMD" = stage ]; then
  [ -n "$SCENE" ] || { echo "clay.sh stage: --scene FILE is required" >&2; exit 2; }
  for f in "$SCENE" "$DO" "$CAMERA"; do case "$f" in ""|res://*|user://*) ;; *) [ -f "$f" ] || { echo "clay.sh stage: no such file: $f" >&2; exit 2; } ;; esac; done
  abspath "${JSON:-${TMPDIR:-/tmp}/clay_stage_$$.json}"; REPORT="$REPLY"
  [ -n "$DO" ] && { abspath "$DO"; DO="$REPLY"; }; [ "$DO" = "$REPORT" ] && { echo "clay.sh stage: --json would write over the commands ($DO)" >&2; exit 2; }
  gone "$REPORT"; abspath "$SCENE"; A=("stage_scene=$REPLY" "stage_json=$REPORT"); KIND=numbers; AT_=-
  [ -n "$DO" ] && A+=("stage_do=$DO"); [ -n "$CAMERA" ] && { abspath "$CAMERA"; A+=("stage_camera=$REPLY"); }; [ "$SAVE" = none ] && A+=(stage_save=none); [ -n "$SAVE" ] && [ "$SAVE" != none ] && { abspath "$SAVE"; A+=("stage_save=$REPLY"); }
  if [ -n "$OUT" ]; then
    abspath "$OUT"; A+=("stage_out=$REPLY" "stage_at=${AT:-${FRAMES:-0}}"); KIND="$PICTURES"; AT_="$POS"
    [ -n "$SIZE" ] && A+=("stage_size=$SIZE"); [ -n "$THEME" ] && A+=("stage_theme=$THEME"); [ -n "$FINISH" ] && A+=("stage_finish=$FINISH")
  fi
  "${RUN[@]}" "$G" "$PROJECT" "${CLAY_LIMIT:-300}" "$KIND" "$AT_" res://addons/godot_clay/cli/stage_cli.gd "${A[@]}" "${EXTRA[@]}" >&2; rc=$?
  if [ -f "$REPORT" ]; then show "$REPORT"; else no_report; fi
  [ -z "$JSON" ] && rm -f "$REPORT"; exit $rc
fi
if [ "$CMD" = batch ]; then
  [ -n "$BATCH" ] || { echo "clay.sh batch: --batch jobs.json is required" >&2; exit 2; }
  [ -f "$BATCH" ] || { echo "clay.sh batch: no such file: $BATCH" >&2; exit 2; }
  SCENE="${SCENE:-batch}"; CAMERA="${CAMERA:-batch}"
fi
[ -n "$SCENE" ] && [ -n "$CAMERA" ] || { echo "clay.sh: --scene and --camera are required" >&2; exit 2; }
A=()
if [ "$CMD" = batch ]; then { abspath "$BATCH"; A+=("clay_batch=$REPLY"); }; else abspath "$CAMERA"; A=("clay_scene=$SCENE" "clay_camera=$REPLY"); fi
[ -n "$ANIM" ] && A+=("clay_anim=$ANIM")
[ -n "$FIRST" ] && A+=("clay_first=$FIRST")
[ -n "$LAST" ] && A+=("clay_last=$LAST")
[ -n "$SIZE" ] && A+=("clay_size=$SIZE")
[ -n "$LOOK" ] && A+=("clay_look=$LOOK")
[ -n "$THEME" ] && A+=("clay_theme=$THEME")
DRV=(); [ -n "$DRIVER" ] && DRV=(--rendering-driver "$DRIVER")
WRAP=(); [ -n "${CLAY_WRAP:-}" ] && read -r -a WRAP <<< "$CLAY_WRAP"

if [ "$CMD" = tool ]; then
  [ -n "$OUT" ] && { abspath "$OUT/x"; A+=("clay_out=${REPLY%/x}"); }
  POS=(); [ "${CLAY_OFFSCREEN:-0}" = 1 ] && { POS=(--position -32000,-32000); A+=("clay_offscreen=1"); }
  abspath "${TMPDIR:-/tmp}/clay_tool_$$.log"; LOG="$REPLY"
  export GPU_LIMIT="${GPU_LIMIT:-${CLAY_LIMIT:-28800}}"     # tools/gpu_queue.sh ends what draws for 5 minutes, but here somebody works in the window
  "${WRAP[@]}" timeout "${CLAY_LIMIT:-28800}" "$G" "${DRV[@]}" "${POS[@]}" --log-file "$LOG" --path "$PROJECT" res://addons/godot_clay/tool/camtool.tscn -- "${A[@]}" "clay_log=$LOG" "${EXTRA[@]}" >&2
  rc=$?
  grep -a "\[camtool\]\|\[camtest\]\|SCRIPT ERROR\|Parse Error" "$LOG" 2>/dev/null | tail -80
  rm -f "$LOG"
  exit $rc
fi

[ -n "$FRAMES" ] && A+=("clay_frames=$FRAMES")
[ -n "$PREFIX" ] && A+=("clay_prefix=$PREFIX")
abspath "${JSON:-${TMPDIR:-/tmp}/clay_report_$$.json}"; REPORT="$REPLY"
A+=("clay_json=$REPORT")
gone "$REPORT"
if [ "$CMD" = info ]; then
  stay "$G" "$PROJECT" "${CLAY_LIMIT:-300}" numbers - res://addons/godot_clay/cli/clay_cli.gd "${A[@]}" "${EXTRA[@]}" >&2
  rc=$?
else
  if [ "$CMD" = batch ]; then
    [ -n "$OUT" ] && { [ -d "$OUT" ] || mkdir -p "$OUT"; stay_folder "$OUT"; A+=("clay_out=$REPLY"); }   # the default of jobs without their own out
  else
    [ -n "$OUT" ] || { echo "clay.sh stills: --out DIR is required" >&2; exit 2; }
    [ -d "$OUT" ] || mkdir -p "$OUT"
    stay_folder "$OUT"; A+=("clay_out=$REPLY")
  fi
  "${RUN[@]}" "$G" "$PROJECT" "${CLAY_LIMIT:-300}" "$PICTURES" "$POS" res://addons/godot_clay/cli/clay_cli.gd "${A[@]}" "${EXTRA[@]}" >&2
  rc=$?
fi
if [ -f "$REPORT" ]; then show "$REPORT"; else no_report; fi
[ -z "$JSON" ] && rm -f "$REPORT"
exit $rc
