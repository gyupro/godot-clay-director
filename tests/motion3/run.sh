#!/usr/bin/env bash
# tests/motion3/run.sh — the motion3 port against CozyClay 3.3.10 itself.   bash tests/motion3/run.sh [joints | fix | fix:2/6 ...]
# License: AGPL-3.0-or-later (godot_clay). First Node writes the references, one set after the other, each with at most 4 processes; then Godot runs, one
# process at a time and each at most CLAY_LIMIT seconds (170): the long set is cut into parts for it. On a machine that others use too, CLAY_WRAP is what each
# Godot run is started with, a lock for example: it is held for one part and let go before the next.
#   LONG=1 run.sh fix pipeline   also the few takes that are left out because one alone takes minutes (900 s for a part), and how long each part took.
#   run.sh refs [set ...]   writes the references and stops, no Godot: do it first when this whole script is to be run under a lock.
#   run.sh native   the compiled part (native/clay_rs) against the same calculation in GDScript, to the last bit; left out where it is not built.
set -uo pipefail
cd "$(dirname "$0")/../.."; ROOT="$(pwd -W 2>/dev/null || pwd)"
# shellcheck disable=SC1091
[ -f .clay.env ] && . ./.clay.env
G="${GODOT:-godot}"; REF="$(bash tools/fetch_cozyclay_ref.sh)" || exit 2
T=out/test/motion3; mkdir -p "$T"; export CCLAY_POSE_WASM=0
ONLY_REFS=""; [ "${1:-}" = refs ] && { ONLY_REFS=1; shift; }
SETS=("$@"); if [ $# = 0 ]; then for t in joints hands pose channels compile qa fix spec pipeline repair rigs take figure player moves posing own tools kept texts source samples views pose_ops physics native; do [ -f "tests/motion3/test_$t.gd" ] && SETS+=("$t"); done; fi
declare -A PARTS=([fix]=6 [spec]=3 [pipeline]=8 [repair]=2 [kept]=2)
# rig import, the figures and posing by hand are compared with the original on three.js
case " ${SETS[*]} " in *" rigs"*|*" figure"*|*" posing"*) bash tools/fetch_three_ref.sh > /dev/null || exit 2 ;; esac
# a reference is written again only when its script changes (the original is pinned by its checksum)
for s in "${SETS[@]}"; do t="${s%%:*}"; [ "$t" = native ] && t=compile      # its takes are those
  key="$(cat "tests/motion3/ref_$t.mjs" tests/motion3/cases.mjs tests/motion3/broken.mjs tests/motion3/mended.mjs tests/motion3/noise.mjs tests/motion3/spec_cases.mjs tools/fetch_cozyclay_ref.sh tools/fetch_three_ref.sh 2> /dev/null | sha256sum | cut -c1-64)"
  if [ -f "$T/$t.json" ] && [ "$(cat "$T/$t.key" 2>/dev/null)" = "$key" ]; then continue; fi
  rm -f "$T/$t.key"; node "tests/motion3/ref_$t.mjs" "$REF/src" "$T/$t.json" > "$T/$t.ref.log" 2>&1 && echo "$key" > "$T/$t.key" || { echo "[$t] no reference:"; tail -3 "$T/$t.ref.log"; }
done
if [ -n "$ONLY_REFS" ]; then rc=0; for s in "${SETS[@]}"; do t="${s%%:*}"; [ "$t" = native ] && t=compile; [ -f "$T/$t.key" ] && grep -a "^\[ref\]" "$T/$t.ref.log" || { echo "[$t] no reference"; rc=1; }; done; exit $rc; fi
FAILS=0; NOTES="$T/notes.txt"; : > "$NOTES"
part() { # set, share ("" or 2/6), log
  # a parse error would leave Godot waiting: check the script first
  timeout 60 "$G" --headless --path . --check-only -s "res://tests/motion3/test_$1.gd" > "$3" 2>&1 || return 90
  timeout "${CLAY_LIMIT:-$([ -n "${LONG:-}" ] && echo 900 || echo 170)}" "$G" --headless --path . -s "res://tests/motion3/test_$1.gd" -- ref="$ROOT/$T/$1.json" ${2:+part=$2} ${LONG:+long=1} > "$3" 2>&1
}
export -f part; export G ROOT T LONG="${LONG:-}"
native() { # no reference and no tolerance: what the library makes against what the scripts make
  local p f log rc
  for p in num pose touch curves "moves threads" "moves size=0.8" cases:1/3 cases:2/3 cases:3/3; do
    case "$p" in moves*|cases*) f=test_native.gd ;; *) f="test_native_$p.gd"; p="" ;; esac
    log="$T/${f%.gd}${p:+.${p//[ :=\/]/_}}.log"
    # shellcheck disable=SC2086
    ${CLAY_WRAP:-} timeout "${CLAY_LIMIT:-170}" "$G" --headless --path . -s "res://tests/motion3/$f" -- $p > "$log" 2>&1; rc=$?
    grep -aq "no library:" "$log" && { echo "[native] left out: the compiled part is not built here (bash native/build.sh)"; return; }
    grep -a "FAIL\|DONE fails=\|ERROR\|res://.*gd:" "$log" | head -40
    [ $rc = 0 ] && grep -aq "DONE fails=0" "$log" || { echo "[native ${f%.gd} $p] FAILED (exit $rc)"; FAILS=$((FAILS + 1)); }
  done
}
for s in "${SETS[@]}"; do
  [ "$s" = native ] && { native; continue; }
  t="${s%%:*}"; cat "$T/$t.ref.log"; SHARES=(); n="${PARTS[$t]:-1}"
  if [ "$s" != "$t" ]; then SHARES=("${s#*:}"); elif [ "$n" -gt 1 ]; then for k in $(seq "$n"); do SHARES+=("$k/$n"); done; else SHARES=(""); fi
  for p in "${SHARES[@]}"; do
    log="$T/$t${p:+.${p/\//of}}.log"; t0=$SECONDS; ${CLAY_WRAP:-} bash -c 'part "$@"' _ "$t" "$p" "$log"; rc=$?
    if [ $rc = 90 ]; then grep -a "ERROR\|res://" "$log" | head -20; else grep -a "^\[m3\|SCRIPT ERROR\|Parse Error\|res://.*gd:" "$log" | awk -v most="${CLAY_LINES:-200}" 'NR <= most || /DONE fails=/ { print; next } { left += 1 } END { if (left) print "(" left " more lines in the log)" }'; fi
    # a script error kills the process with exit code 0: only a test that reached its end has passed
    [ $rc = 0 ] && grep -aq "DONE fails=0" "$log" || { echo "[$t${p:+ $p}] FAILED (exit $rc)"; FAILS=$((FAILS + 1)); }
    [ -n "${LONG:-}" ] && echo "[$t${p:+ $p}] $((SECONDS - t0)) s with the wait"
    grep -a "DONE fails=" "$log" | sed -n 's/.*DONE fails=[0-9]*  */; /p' >> "$NOTES"
  done
done
# the parts of the sets that count three kinds of takes, as one line each
NOTE=""
for t in fix pipeline; do
  NOTE+="$(sed -n "s/^; $t: //p" "$NOTES" | awk -v t="$t" '{ gsub(/[(),;]/, " "); for (i = 1; i < NF; i++) { if ($(i+1) == "takes") n += $i; if ($i == "exact") e += $(i+1); if ($i == "original" && $(i-1) == "the") { k += 1; if (k % 2) o += $(i+1); else u += $(i+1) } if ($i == "difference" && $(i+1) > d) d = $(i+1); if ($i == "of" && $(i+1) == "them") a += $(i-1); if ($i == "fails") f += $(i+1) } }
    END { if (NR) printf "\n  %s: %d takes, exact %d, other take of the original %d, unstable in the original %d (largest difference %.4f m%s), fails %d", t, n, e, o, u, d, a ? "; " a " of them to 0.01 mm, only another frame named" : "", f }')"
done
printf "motion3 FAILS=%s%b\n" "$FAILS" "$NOTE"; [ $FAILS = 0 ]
