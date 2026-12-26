#!/usr/bin/env bash
# The films of demo/cozy.                AGPL-3.0-or-later (godot_clay)
#   bash demo/cozy/run.sh <film> check                          sets it up without a window, compiles the motions, says what is wrong
#   bash demo/cozy/run.sh <film> draw frames=0..95:12 size=640x360        pictures: out/cc/<film>/draw.png
#   bash demo/cozy/run.sh <film> sheet                          beside the original's: out/cc/<film>/both_*.png
#   bash demo/cozy/run.sh words essentials [walkTo]             what a motion spec may say: essentials, skills, channels, goals, objects, anchors ..
#   bash demo/cozy/run.sh <film> film [part=600] [from= to=]    out/cc/<film>/<film>.mp4 (720p; a long one is drawn in parts so that others get their turn)
main() {          # read whole before it runs: the file may change meanwhile
case "$0" in */*) cd "${0%/*}/../.." || exit 1 ;; *) cd ../.. || exit 1 ;; esac
. addons/godot_clay/bin/stay.sh; stay_folder .; HERE="$REPLY"          # Godot stays open between two commands
[ -f .clay.env ] && . ./.clay.env; [ -n "$COZYCLAY" ] && export COZYCLAY; [ -n "$CLAY_PICTURES" ] && export CLAY_PICTURES
GODOT="${GODOT:-godot}"; film="$1"; mode="${2:-check}"; shift 2 2>/dev/null
[ -n "$film" ] || { sed -n 2,8p "$0"; exit 2; }
[ "$film" = words ] && { set -- "topic=$mode" "name=$1"; mode=words; film=park; wide=6000; }
log="out/cc/$film/run_$mode.log"; [ -d "out/cc/$film" ] || mkdir -p "out/cc/$film"
quiet() { local a; while IFS= read -r a || [ -n "$a" ]; do case "$a" in ""|"Godot Engine"*|D3D12*|Vulkan*|*"leaked at exit"*|*PagedAllocator*|*paged_allocator*|*"BUG: Unreferenced"*|*string_name.cpp*) ;; *) printf '%s\n' "${a:0:${wide:-600}}" ;; esac; done; }
# The line for the graphics card (CLAY_WRAP) is joined only when the film is read, its set built and its motions made: film.gd asks (<turn>.ask), draws when it is told
# to (<turn>.go) and says when it is over. Who has the turn holds it as long as the program lives; who draws too long is ended.
turn=""
line() {
  local p="$1"; while kill -0 $p 2>/dev/null && [ ! -e "$turn.ask" ]; do sleep 0.05; done; [ -e "$turn.ask" ] || return
  $CLAY_WRAP bash -c 'kill -0 $2 2>/dev/null && : > "$1.go"; while kill -0 $2 2>/dev/null && [ ! -e "$1.over" ]; do sleep 0.05; done' line "$turn" $p; [ $? = 124 ] && kill $p
}
# godot numbers|pictures-<driver> <x,y of the window> <words for film.gd>
godot() {
  local c; set -- "$GODOT" "$HERE" "${CLAY_LIMIT:-7200}" "$1" "$2" res://demo/cozy/kit/film.gd "${@:3}"
  if [ -n "$turn" ]; then bash addons/godot_clay/bin/stay.sh "$@" > "$log" 2>&1 & c=$!; line $c >> "$log" 2>&1 & wait $c; c=$?
  else stay "$@" > "$log" 2>&1; c=$?; fi
  quiet < "$log"; return $c
}
draw() {
  local at=-32000,-32000 a c; for a in ${CLAY_WRAP:-}; do case "$a" in GPU_CORNER=*) at="${a#*=}" ;; esac; done
  if [ -n "${CLAY_WRAP:-}" ] && [ "${GPU_LOCK_HELD:-0}" != 1 ]; then turn="$HERE/out/cc/$film/turn_$$"; set -- "$@" "turn=$turn"; fi
  godot "pictures-${CLAY_DRIVER:-vulkan}" "$at" "film=$film" "$@"; c=$?
  [ -n "$turn" ] && { : > "$turn.over"; wait; rm -f "$turn".*; turn=""; }; return $c
}
case "$mode" in
  words) godot numbers - mode=words "$@" ;;
  check) godot numbers - "film=$film" mode=check "$@" ;;
  draw|sheet) draw "mode=$mode" "$@" ;;
  film)
    part=600; from=0; to=; rest=(); for a in "$@"; do case "$a" in part=*) part="${a#*=}" ;; from=*) from="${a#*=}" ;; to=*) to="${a#*=}" ;; *) rest+=("$a") ;; esac; done
    t0=$SECONDS; dir="out/cc/$film"; rm -f "$dir"/part_*.mp4; b=$((from + part - 1)); [ -n "$to" ] && [ $b -gt "$to" ] && b=$to
    draw mode=film "from=$from" "to=$b" tell=1 "${rest[@]}" || exit 1          # the first part tells how long the film is
    n=""; while read -r a b c; do [ "$a" = "$film:" ] && { n="$b"; break; }; done < "$log"; [ -n "$n" ] || exit 1; [ -n "$to" ] && [ "$to" -lt "$n" ] || to=$((n - 1))
    for ((a = from + part; a <= to; a += part)); do b=$((a + part - 1)); [ $b -gt $to ] && b=$to; draw mode=film "from=$a" "to=$b" "${rest[@]}" || exit 1; done
    set -- "$dir"/part_*.mp4
    if [ $# = 1 ]; then mv -f "$1" "$dir/$film.mp4"
    else for a in "$@"; do echo "file '${a##*/}'"; done > "$dir/parts.txt"; ffmpeg -y -loglevel error -f concat -i "$dir/parts.txt" -c copy -movflags +faststart "$dir/$film.mp4" || exit 1; rm -f "$@" "$dir/parts.txt"; fi
    echo "out/cc/$film/$film.mp4: $((to - from + 1)) frames, $((SECONDS - t0)) s" ;;
  *) echo "no mode called $mode (check, draw, sheet, film)"; exit 2 ;;
esac
}
main "$@"; exit $?
