#!/usr/bin/env bash
# tests/rig/run.sh — rigging, posing and curves against Blender 5.2 itself.   bash tests/rig/run.sh [armature weights ...]
# License: AGPL-3.0-or-later (godot_clay). First Blender writes the references in the background (one run at a time, no window, no GPU), each again only
# when its script changes; then Godot runs, one process at a time, each at most CLAY_LIMIT seconds (170). On a machine that others use too, CLAY_WRAP is
# what each Godot run is started with, a lock for example. ONE=1: all sets under one hold of that lock, for sets that take seconds.
#   run.sh refs [set ...]   writes the references and stops, no Godot.
# Env (or .clay.env): GODOT, CLAY_WRAP, BLENDER (default: blender)
set -uo pipefail
cd "$(dirname "$0")/../.."; ROOT="$(pwd -W 2>/dev/null || pwd)"
# shellcheck disable=SC1091
[ -f .clay.env ] && . ./.clay.env
G="${GODOT:-godot}"; B="${BLENDER:-blender}"; R=out/ref/rig; T=out/test/rig; mkdir -p "$R" "$T"; : > out/.gdignore
ONLY_REFS=""; [ "${1:-}" = refs ] && { ONLY_REFS=1; shift; }
SETS=("$@"); if [ $# = 0 ]; then for t in armature weights curves constraints ik posing layers import command; do [ -f "tests/rig/test_$t.gd" ] && SETS+=("$t"); done; fi
rc=0
for s in "${SETS[@]}"; do t="${s%%:*}"; [ -f "tests/rig/ref/$t.py" ] || continue
  key="$(cat "tests/rig/ref/$t.py" tests/rig/ref/_*.py | sha256sum | cut -c1-64)"
  if [ -f "$R/$t.json" ] && [ "$(cat "$R/$t.key" 2>/dev/null)" = "$key" ]; then continue; fi
  rm -f "$R/$t.key"; timeout 300 "$B" -b --factory-startup --python-exit-code 1 -P "tests/rig/ref/$t.py" -- "$ROOT/$R/$t.json" > "$R/$t.log" 2>&1 && echo "$key" > "$R/$t.key" || { echo "[$t] no reference:"; grep -av "^$" "$R/$t.log" | tail -8; rc=1; }
done
for s in "${SETS[@]}"; do grep -ah "^\[ref\]" "$R/${s%%:*}.log" 2>/dev/null; done
[ -n "$ONLY_REFS" ] && exit $rc
one() { # set[:part]
  local t="${1%%:*}" p="" log; [ "$1" != "$t" ] && p="${1#*:}"; log="$T/$t${p:+.${p/\//of}}.log"
  # a parse error would leave Godot waiting: check the script first
  timeout 60 "$G" --headless --path . --check-only -s "res://tests/rig/test_$t.gd" > "$log" 2>&1 || { grep -a "ERROR\|res://" "$log" | head -20; echo "[$1] FAILED (does not parse)"; return 1; }
  timeout "${CLAY_LIMIT:-170}" "$G" --headless --path . -s "res://tests/rig/test_$t.gd" -- ref="$ROOT/$R/$t.json" out="$ROOT/$T" ${p:+part=$p} ${KEEP:+keep=1} ${MOST:+most=$MOST} > "$log" 2>&1; local rc=$?
  grep -a "^\[rig\|SCRIPT ERROR\|Parse Error\|res://.*gd:" "$log" | head -${CLAY_LINES:-80}
  # a script error kills the process with exit code 0: only a test that reached its end has passed
  [ $rc = 0 ] && grep -aq "DONE fails=0" "$log" || { echo "[$1] FAILED (exit $rc)"; return 1; }
}
each() { local n=0; for s in "$@"; do one "$s" || n=$((n + 1)); done; return $n; }
export -f one each; export G ROOT R T
if [ -n "${ONE:-}" ]; then ${CLAY_WRAP:-} bash -c 'each "$@"' _ "${SETS[@]}"; FAILS=$?
else FAILS=0; for s in "${SETS[@]}"; do ${CLAY_WRAP:-} bash -c 'one "$1"' _ "$s" || FAILS=$((FAILS + 1)); done; fi
for s in "${SETS[@]}"; do t="${s%%:*}"; [ -f "tests/rig/after_$t.py" ] || continue      # what Godot wrote, read by Blender
  timeout 170 "$B" -b --factory-startup --python-exit-code 1 -P "tests/rig/after_$t.py" -- "$ROOT/$T/${t}_again.json" 2>&1 | tee "$T/after_$t.log" | grep -a "^\[rig\|Error"; grep -aq "AFTER ok" "$T/after_$t.log" || rc=$((rc + 1))
done
echo "rig FAILS=$((FAILS + rc))"; [ $((FAILS + rc)) = 0 ]
