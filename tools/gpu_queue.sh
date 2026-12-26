#!/usr/bin/env bash
# One drawing program at a time, first come first served.                AGPL-3.0-or-later (godot_clay)
#   bash tools/gpu_queue.sh <command ...>     waits in line, runs the command alone, gives its exit code (124: ended after GPU_LIMIT)
#   bash tools/gpu_queue.sh --list            who draws and who waits
# Put CLAY_WRAP="bash <this folder>/tools/gpu_queue.sh" into .clay.env and every script here uses it.
# GPU_LOCK: full path of a folder that stands for the graphics card; give the same one to other projects that draw (default out/.gpu.lock). The line is in <GPU_LOCK>.line.
# GPU_LIMIT: seconds a command may draw before it is ended (default 300). GPU_CORNER=x,y: where a window asked for at -32000,-32000 goes.
# Who draws writes into the lock every second and who waits into its ticket: what stood still for a minute was left behind by a killed program and is taken away.
[ $# -gt 0 ] || { echo "usage: bash tools/gpu_queue.sh <command ...> | --list" >&2; exit 2; }
# (a small program started from here costs Git Bash 30 to 60 ms: where bash can do it itself, it does)
case "$0" in */*) HERE="${0%/*}/.." ;; *) HERE=.. ;; esac; was="$PWD"; cd "$HERE" && HERE="$PWD"; cd "$was"; now() { printf -v REPLY '%(%T)T' -1; }
if [ -z "$GPU_LOCK" ] && [ -f "$HERE/.clay.env" ]; then for a in $(. "$HERE/.clay.env"; echo "$CLAY_WRAP" ${GPU_LOCK:+"GPU_LOCK=$GPU_LOCK"}); do case "$a" in GPU_*=*) declare "$a";; esac; done; fi     # called by hand: the same lock as through CLAY_WRAP
args=(); for a in "$@"; do if [ "$a" = "-32000,-32000" ] && [ -n "$GPU_CORNER" ]; then args+=("$GPU_CORNER"); else args+=("$a"); fi; done
[ "${GPU_LOCK_HELD:-0}" = 1 ] && [ "$1" != "--list" ] && exec "${args[@]}"     # inside a command that has the lock already
LOCK="${GPU_LOCK:-$HERE/out/.gpu.lock}"; LOCK="${LOCK%/}"; LINE="$LOCK.line"
[ -d "$LINE" ] || mkdir -p "$LINE" || exit 2
alive() { kill -0 "${1##*-}" 2>/dev/null; }     # a ticket is named <time>-<process>
if [ "$1" = "--list" ]; then
  [ -d "$LOCK" ] && echo "draws: $(cut -c1-200 "$LOCK/owner" 2>/dev/null)" || echo "draws: nobody"
  n=0; for t in "$LINE"/*; do alive "$t" && n=$((n + 1)) && echo "$n. $(cut -d' ' -f2- "$t" | cut -c1-200)"; done; exit 0
fi
LIMIT="${GPU_LIMIT:-300}"; case "$LIMIT" in *[!0-9]*) echo "gpu_queue.sh: GPU_LIMIT is a number of seconds, not $LIMIT" >&2; exit 2;; esac
text="${args[*]}"; text="${text//$'\n'/ }"; me="${EPOCHREALTIME//[.,]/}000-$$"; mine="$LINE/$me"; now; came="$REPLY"; own=""; pid=""; dog=""; bye=""; seen=""; same=0; n=0

tree() { ps -ef | awk -v r="$1" '{ up[$2] = $3 } END { for (p in up) { q = p; for (n = 0; n < 50 && q != r && q in up; n++) q = up[q]; if (q == r) print p } }'; }     # a process and all below it
stop() {     # ends a command and all that it started; they are halted first, so that none starts another one meanwhile
  local t p i; kill -STOP $(tree "$1"); t="$(tree "$1")"
  if [ -e "/proc/$1/winpid" ]; then for p in $t; do set -- "$@" -PID "$(cat "/proc/$p/winpid")"; done; shift; taskkill -T -F "$@"
  else kill $t; kill -CONT $t; for i in 1 2 3 4 5; do sleep 1; kill -0 $t || return; done; kill -9 $t; fi
} > /dev/null 2>&1
free() { local is=""; [ -n "$own" ] && { read -r is < "$LOCK/owner"; } 2>/dev/null; [ -n "$own" ] && [ "$is" = "$own" ] && rm -rf "$LOCK"; }
finish() { [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && stop "$pid"; [ -n "$dog" ] && kill "$dog" 2>/dev/null; [ -e "$mine" ] && rm -f "$mine"; free; }     # told to end: the command ends first, then the next one may draw
still() { local b=""; read -r b 2>/dev/null < "$1"; if [ "$1 $b" = "$seen" ]; then same=$((same + 1)); else seen="$1 $b"; same=0; fi; [ $same -ge 60 ]; }
first() { local t; for t in "$LINE"/*; do [ "$t" = "$mine" ] && return 0; if alive "$t" && ! still "$t"; then return 1; fi; rm -f "$t"; done; }     # names begin with the time: the oldest comes first

trap finish EXIT; trap 'bye=1' INT TERM HUP
while :; do
  echo "$n $came $text" > "$mine"
  if first; then
    mkdir "$LOCK" 2>/dev/null && break
    if [ -e "$LOCK/beat" ]; then still "$LOCK/beat" && rm -rf "$LOCK"
    elif [ -n "$(find "$LOCK" -maxdepth 0 -mmin +30 2>/dev/null)" ]; then rm -rf "$LOCK"; fi     # a lock of another script, which does not write into it
  fi
  [ $n = 0 ] && echo "gpu_queue.sh: another program draws, waiting in line (bash tools/gpu_queue.sh --list shows it)" >&2
  n=$((n + 1)); sleep 1; [ -n "$bye" ] && exit 130
done
echo 0 > "$LOCK/beat"; now; own="$$ $REPLY $text"; echo "$own" > "$LOCK/owner"; rm -f "$mine"; export GPU_LOCK_HELD=1
nice -n 10 "${args[@]}" & pid=$!
( exec 3>&2 > /dev/null 2>&1; t=$SECONDS; n=0     # goes on when this script is killed, until the command is over
  while kill -0 "$pid"; do
    n=$((n + 1)); [ -d "$LOCK" ] && echo $n > "$LOCK/beat"; [ $((n % 60)) = 0 ] && touch "$LOCK"
    if [ $((SECONDS - t)) -ge "$LIMIT" ]; then trap '' TERM; echo "gpu_queue.sh: ended after $LIMIT s, others wait: draw in parts, or set GPU_LIMIT" >&3; stop "$pid"; kill -0 $$ || free; exit 9; fi
    sleep 1 3>&-
  done; kill -0 $$ || free ) & dog=$!
trap 'exit 130' INT TERM HUP; [ -n "$bye" ] && exit 130
wait "$pid" 2>/dev/null; code=$?; pid=""
kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null; [ $? = 9 ] && code=124; dog=""
exit "$code"
