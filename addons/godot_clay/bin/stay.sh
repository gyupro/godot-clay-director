#!/usr/bin/env bash
# Hands a job to a Godot that stays open, and starts that one when there is none.                AGPL-3.0-or-later (godot_clay)
# Godot reads all the scripts of the addon at every start, 3 to 13 seconds; one that stays open has read them. clay.sh and demo/cozy/run.sh come here by themselves.
#   bash addons/godot_clay/bin/stay.sh end                                     ends the ones of this project (before the addon is replaced: they hold its library)
#   stay.sh <godot> <project> <limit> numbers|pictures[-<driver>] <x,y> <job.gd> [key=value ..]     what cli/stay.gd says is printed, its exit code given; 124: longer than <limit> seconds
# CLAY_STAY   seconds without a job after which it ends by itself (default 600). CLAY_STAY=0: a Godot of its own for every command, as before
# It starts anew when a file of the addon has changed. Up to three of a kind stay open, for commands that run at the same time; what comes on top gets a Godot of its own.
# <project>/out/.stay/<kind><n>/:  lock: whose turn   pid, ready, beat: it lives   job: what to do   taken: begun   here: who asked still waits   stop: end now   said_*, done: what came out

stay() {
  local g="$1" project="$2" limit="$3" kind="$4" at="$5"; shift 5
  local base="$project/out/.stay" idle="${CLAY_STAY:-600}" d="" id="" pid="" died=0 n a r="" v last job=() env=()
  for a in "$@"; do case "$a" in *$'\n'*) idle=0 ;; /*|*=/*) case "${OSTYPE:-}" in msys*|cygwin*) case "$a" in *=/*) a="${a%%=*}=$(cygpath -m "${a#*=}")" ;; *) a="$(cygpath -m "$a")" ;; esac ;; esac ;; esac; job+=("$a"); done
  case "$idle" in 0|*[!0-9]*) stay_alone "$@"; return ;; esac
  [ -n "$at" ] && [ -z "${CLAY_NATIVE:-}" ] || { stay_alone "$@"; return; }
  [ -d "$base" ] || { mkdir -p "$base" && echo '*' > "$base/.gitignore"; } || { stay_alone "$@"; return; }
  for n in 1 2 3; do d="$base/$kind$n"; [ -d "$d" ] || mkdir -p "$d"; stay_lock && break; d=""; [ "$idle" -gt 120 ] && idle=120; done          # a second and a third one do not stay long
  [ -n "$d" ] || { stay_alone "$@"; return; }
  for v in COZYCLAY "${!CLAY_@}"; do local -n one="$v"; case "${one+${one@a}:$one}" in *x*:*$'\n'*) ;; *x*:/*) env+=("$v=$(cygpath -m "$one" 2>/dev/null || echo "$one")") ;; *x*:*) env+=("$v=$one") ;; esac; unset -n one; done
  [ -p "$base/wait" ] || mkfifo "$base/wait" 2>/dev/null; local w=""; { exec {w}<>"$base/wait"; } 2>/dev/null || w=""
  trap 'stay_leave; exit 130' INT TERM HUP
  for n in 1 2 3; do
    stay_lives || stay_start || break
    id="${EPOCHREALTIME//[.,]/}_$$"; echo "$id 0" > "$d/here"; printf '%s\n' "$id" "$at" "${env[@]}" "" "${job[@]}" end > "$d/job"
    r=""; last=$SECONDS; while [ $((SECONDS - last)) -lt 5 ]; do stay_read taken && { r=1; break; }; stay_lives || break; stay_wait; done
    [ -n "$r" ] || { stay_end; continue; }          # it does not listen any more
    last=$SECONDS; v=$SECONDS; r=""
    until stay_read done; do
      stay_wait; [ $SECONDS = "$v" ] && continue; v=$SECONDS; echo "$id $v" > "$d/here"
      if [ $((SECONDS - last)) -ge "$limit" ]; then stay_leave; tail -c 20000 "$d/log" >&2; echo "stay.sh: ended after $limit s" >&2; r=124; break; fi
      stay_lives || { stay_read done && break; tail -c 4000 "$d/log" >&2; echo "stay.sh: Godot ended in the middle of it, once more with a new one" >&2; r=again; died=$((died + 1)); break; }
    done
    case "$r" in again) [ "$died" -lt 2 ] && continue; rm -f "$d/lock"; r=alone; break ;; alone) break ;; esac
    if [ "$r" != 124 ]; then while IFS= read -r a || [ -n "$a" ]; do printf '%s\n' "$a"; done < "$d/said"; fi
    [ -n "$w" ] && exec {w}>&-; trap - INT TERM HUP; return "$r"
  done
  [ "$r" = alone ] || rm -f "$d/lock"
  [ -n "$w" ] && exec {w}>&-; trap - INT TERM HUP; stay_alone "$@"
}
stay_folder() {          # REPLY: a folder as Godot understands it (Windows form under Git Bash). A small program started from here costs Git Bash 30 to 60 ms: this does without
  local was="$PWD"; REPLY="$1"; cd -- "$1" > /dev/null 2>&1 || return
  case "${OSTYPE:-}:$PWD" in msys*:/[a-zA-Z]/*) REPLY="${PWD:1:1}"; REPLY="${REPLY^^}:${PWD:2}" ;; *) REPLY="$(pwd -W 2>/dev/null || pwd)" ;; esac; cd -- "$was"
}
# as before there was one that stays: Godot starts, does it and ends
stay_alone() {
  local o=(); stay_options "$at"; [ "${STAY_ITSELF:-0}" = 1 ] && exec timeout "$limit" "$g" "${o[@]}" --path "$project" -s res://addons/godot_clay/cli/stay.gd -- "$@"
  timeout "$limit" "$g" "${o[@]}" --path "$project" -s res://addons/godot_clay/cli/stay.gd -- "$@"
}
stay_options() { case "$kind" in numbers) o=(--headless) ;; *) case "$kind" in *-*) o=(--rendering-driver "${kind#*-}") ;; esac; [ -n "$1" ] && o+=(--position "$1" --resolution 64x64) ;; esac; }
stay_lock() {
  local p i; for i in 1 2; do
    set -C; { echo $$ > "$d/lock"; } 2>/dev/null; p=$?; set +C; [ $p = 0 ] && return 0
    p=""; { read -r p < "$d/lock"; } 2>/dev/null; [ -n "$p" ] && kill -0 "$p" 2>/dev/null && return 1; rm -f "$d/lock"
  done; return 1
}
stay_lives() { [ -e "$d/ready" ] && { read -r pid < "$d/pid"; } 2>/dev/null && kill -0 "$pid" 2>/dev/null; }
stay_read() { local x="" y=""; { read -r x y < "$d/$1"; } 2>/dev/null; [ "$x" = "$id" ] && r="$y"; }
stay_wait() { if [ -n "$w" ]; then read -rt 0.02 -u "$w"; else sleep 0.05; fi; }
stay_leave() { echo "$id" > "$d/stop"; rm -f "$d/lock"; }
stay_end() {          # told to end; one that does not hear that either is ended from outside
  echo all > "$d/stop"; local i; for i in {1..60}; do stay_lives || return 0; stay_wait; done; rm -f "$d/ready"; kill "$pid" 2>/dev/null
  if command -v powershell > /dev/null; then powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"name like 'Godot%'\" | Where-Object { \$_.CommandLine -like '*stay=$d *' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" > /dev/null 2>&1; fi
}
stay_start() {
  local o=() i=$SECONDS; stay_options -32000,-32000; rm -f "$d"/{ready,pid,beat,job,taken,done,stop,said,log}
  if [ -n "$w" ]; then "$g" "${o[@]}" --path "$project" -s res://addons/godot_clay/cli/stay.gd -- "stay=$d" "idle=$idle" < /dev/null > "$d/log" 2>&1 {w}>&- &
  else "$g" "${o[@]}" --path "$project" -s res://addons/godot_clay/cli/stay.gd -- "stay=$d" "idle=$idle" < /dev/null > "$d/log" 2>&1 & fi
  pid=$!; disown "$pid"; echo "$pid" > "$d/pid"
  while kill -0 "$pid" 2>/dev/null && [ $((SECONDS - i)) -lt 40 ]; do [ -e "$d/ready" ] && return 0; stay_wait; done
  kill "$pid" 2>/dev/null; cat "$d/log" >&2; return 1
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  if [ "${1:-}" = end ]; then
    case "$0" in */*) stay_folder "${0%/*}/../../.." ;; *) stay_folder ../../.. ;; esac; HERE="$REPLY"; w=""; n=0
    for d in "$HERE"/out/.stay/*/; do d="${d%/}"; stay_lives && { stay_end; n=$((n + 1)); }; done; echo "stay.sh: $n ended"; exit 0
  fi
  [ $# -ge 6 ] || { sed -n 2,9p "$0"; exit 2; }
  STAY_ITSELF=1; stay "$@"; exit $?
fi
