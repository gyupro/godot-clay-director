#!/usr/bin/env bash
# tools/fetch_csg_ref.sh — three-bvh-csg 0.0.18 and three-mesh-bvh 0.9.16 (both MIT, Garrett Johnson), with which CozyClay cuts one clay part out of another,
# beside three.js in out/ref/ (tests only, not committed, never part of the addon).      License of this script: AGPL-3.0-or-later (godot_clay).
# Nothing is installed and no script of theirs runs: the packages are unpacked and imported by the reference scripts in Node.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out/ref; : > out/.gdignore; cd out/ref
one() { # name version sha512
  [ -f "node_modules/$1/package.json" ] && return 0
  [ -f "$1-$2.tgz" ] || npm pack "$1@$2" --silent > /dev/null
  [ "$(openssl dgst -sha512 -binary "$1-$2.tgz" | base64 -w0)" = "$3" ] || { echo "$1-$2.tgz: SHA-512 differs from the one this port was made from" >&2; exit 1; }
  mkdir -p "node_modules/$1" && tar -xzf "$1-$2.tgz" -C "node_modules/$1" --strip-components=1 package/src package/package.json package/LICENSE
}
one three-bvh-csg 0.0.18 "M3GCZMmGFgASGuDf+YMamM83nVlD/vdwzVHcYbFxgW+g1S7/nKPiuY00YVHOMbjmJPh8mLevGZL65ItHUuGt2w=="
one three-mesh-bvh 0.9.16 "2RK+5MJOaiHJhopURn2CUkOHiF3tFloD0uZBfhebV0CKB7mgVLpWUWaDpOyhNJRDkKKe7x4rRfTHZ32GwpXdkw=="
echo "out/ref/node_modules"
