#!/usr/bin/env bash
# tests/export/run.sh — shots, cuts and what goes out of a film against CozyClay 3.3.10 itself.   bash tests/export/run.sh [shots | camera ...]
# License: AGPL-3.0-or-later (godot_clay). First Node writes the references (kept until a script of theirs changes), then Godot runs, one process at a time and
# each at most CLAY_LIMIT seconds (170). On a machine that others use too, CLAY_WRAP is what the Godot runs are started with, all of them in one go.
# pixels_gpu, passes and film_out draw: they need a graphics card and run only when they are named.
#   run.sh refs [set ...]   writes the references and stops, no Godot.   CLAY_PART=1/4 run.sh travel   one part of a set that compiles many motions.
set -uo pipefail
cd "$(dirname "$0")/../.."; ROOT="$(pwd -W 2>/dev/null || pwd)"
# shellcheck disable=SC1091
[ -f .clay.env ] && . ./.clay.env
G="${GODOT:-godot}"; REF="$(bash tools/fetch_cozyclay_ref.sh)" || exit 2
bash tools/fetch_three_ref.sh > /dev/null || exit 2
T=out/test/export; mkdir -p "$T"
ONLY_REFS=""; [ "${1:-}" = refs ] && { ONLY_REFS=1; shift; }
SETS=("$@"); if [ $# = 0 ]; then for f in tests/export/ref_*.mjs; do t="${f##*/ref_}"; SETS+=("${t%.mjs}"); done; fi
# sets that draw: their references are those of other sets, or worked out by hand; they start only when named
drawn() { case "$1" in pixels_gpu | passes | film_out) return 0;; esac; return 1; }
of() { [ "$1" = pixels_gpu ] && echo pixels || echo "$1"; }
for u in "${SETS[@]}"; do
  t="$(of "$u")"; [ -f "tests/export/ref_$t.mjs" ] || continue
  key="$(cat "tests/export/ref_$t.mjs" tests/export/make.mjs tests/export/studio.mjs tests/export/stubs.mjs tests/stage/rand.mjs tools/fetch_cozyclay_ref.sh tools/fetch_three_ref.sh | sha256sum | cut -c1-64)"
  if [ -f "$T/$t.json" ] && [ "$(cat "$T/$t.key" 2>/dev/null)" = "$key" ]; then continue; fi
  rm -f "$T/$t.key"; node "tests/export/ref_$t.mjs" "$REF/src" "$T/$t.json" > "$T/$t.ref.log" 2>&1 && echo "$key" > "$T/$t.key" || { echo "[$t] no reference:"; tail -3 "$T/$t.ref.log"; }
done
for u in "${SETS[@]}"; do t="$(of "$u")"; [ -f "$T/$t.ref.log" ] && grep -a "^\[ref\]" "$T/$t.ref.log"; done
[ -n "$ONLY_REFS" ] && exit 0
godots() {
  FAILS=0
  for t in "$@"; do
    log="$T/$t.log"; rm -f "$log"
    # a script that does not load would leave Godot waiting: --quit-after ends it
    if drawn "$t"; then HOW=(${CLAY_DRIVER:+--rendering-driver "$CLAY_DRIVER"} --position "${CLAY_CORNER:--32000,-32000}" --resolution 1x1); else HOW=(--headless --quit-after 3); fi
    timeout "${CLAY_LIMIT:-170}" "$G" "${HOW[@]}" --path . -s "res://tests/export/test_$t.gd" -- ref="$ROOT/$T/$(of "$t").json" ${CLAY_PART:+part=$CLAY_PART} > "$log" 2>&1
    grep -a "^\[$t\]\|SCRIPT ERROR\|Parse Error\|res://.*gd:" "$log" | cut -c1-600 | head -60
    grep -aq "DONE fails=0" "$log" || { echo "[$t] FAILED"; FAILS=$((FAILS + 1)); }
  done
  echo "export FAILS=$FAILS"; [ $FAILS = 0 ]
}
export -f godots drawn of; export G ROOT T
${CLAY_WRAP:-} bash -c 'godots "$@"' _ "${SETS[@]}"
