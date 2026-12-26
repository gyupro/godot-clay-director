#!/usr/bin/env bash
# tests/stage/run.sh — the stage (things, light, cut-outs) against CozyClay 3.3.10 itself.   bash tests/stage/run.sh [things | recipe ...]
# License: AGPL-3.0-or-later (godot_clay). First Node writes the references (kept until a script of theirs changes), then Godot runs, one process at a time and
# each at most CLAY_LIMIT seconds (170). On a machine that others use too, CLAY_WRAP is what each of the Godot runs is started with.
#   CLAY_STAGE_ALL=1  the whole of those sets that otherwise take a part of their cases (facts: 12 of 60).
#   run.sh refs [set ...]   writes the references and stops, no Godot.
set -uo pipefail
cd "$(dirname "$0")/../.."; ROOT="$(pwd -W 2>/dev/null || pwd)"
# shellcheck disable=SC1091
[ -f .clay.env ] && . ./.clay.env
G="${GODOT:-godot}"; REF="$(bash tools/fetch_cozyclay_ref.sh)" || exit 2
bash tools/fetch_three_ref.sh > /dev/null && bash tools/fetch_csg_ref.sh > /dev/null || exit 2
T=out/stage; mkdir -p "$T"
ONLY_REFS=""; [ "${1:-}" = refs ] && { ONLY_REFS=1; shift; }
SETS=("$@"); if [ $# = 0 ]; then for f in tests/stage/ref_*.mjs; do t="${f##*/ref_}"; SETS+=("${t%.mjs}"); done; fi
for t in "${SETS[@]}"; do
  key="$(cat "tests/stage/ref_$t.mjs" tests/stage/rand.mjs tests/stage/csg.mjs tests/stage/files.mjs tests/stage/png.mjs tools/fetch_cozyclay_ref.sh tools/fetch_three_ref.sh tools/fetch_csg_ref.sh | sha256sum | cut -c1-64)"
  if [ -f "$T/$t.json" ] && [ "$(cat "$T/$t.key" 2>/dev/null)" = "$key" ]; then continue; fi
  rm -f "$T/$t.key"; node "tests/stage/ref_$t.mjs" "$REF/src" "$T/$t.json" > "$T/$t.ref.log" 2>&1 && echo "$key" > "$T/$t.key" || { echo "[$t] no reference:"; tail -3 "$T/$t.ref.log"; }
done
for t in "${SETS[@]}"; do grep -a "^\[ref\]" "$T/$t.ref.log"; done
[ -n "$ONLY_REFS" ] && exit 0
godots() {
  FAILS=0
  for t in "$@"; do
    log="$T/$t.log"; rm -f "$log"
    # a script that does not load would leave Godot waiting: --quit-after ends it
    timeout "${CLAY_LIMIT:-170}" "$G" --headless --quit-after 3 --path . -s "res://tests/stage/test_$t.gd" -- ref="$ROOT/$T/$t.json" ${CLAY_STAGE_ALL:+all=1} > "$log" 2>&1
    grep -a "^\[$t\]\|SCRIPT ERROR\|Parse Error\|res://.*gd:" "$log" | cut -c1-600 | awk 'NR <= 60 || /DONE fails=/'
    grep -aq "DONE fails=0" "$log" || { echo "[$t] FAILED"; FAILS=$((FAILS + 1)); }
  done
  return $FAILS
}
export -f godots; export G ROOT T
BAD=0; for t in "${SETS[@]}"; do ${CLAY_WRAP:-} bash -c 'godots "$@"' _ "$t" || BAD=$((BAD + 1)); done
echo "stage FAILS=$BAD"; [ $BAD = 0 ]
