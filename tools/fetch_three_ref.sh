#!/usr/bin/env bash
# tools/fetch_three_ref.sh — three.js (MIT), which CozyClay's figures and hand posing are written on, beside the reference release in out/ref/ (tests only, not committed).
# License of this script: AGPL-3.0-or-later (godot_clay). Nothing is installed: the package is unpacked and imported by the reference scripts in Node.
set -euo pipefail
cd "$(dirname "$0")/.."
V=0.187.0; SHA="Qiu7R+Cmh8CstZsY1uJOSWnVlfo7ZtNLV7mF8Jltk3LB3AtDu9cRZlcnRKkAk8Y4z6KKw35z7Y7Urd7jWY8etA=="
mkdir -p out/ref; : > out/.gdignore; cd out/ref
[ -f node_modules/three/build/three.module.js ] && { echo "out/ref/node_modules/three"; exit 0; }
[ -f "three-$V.tgz" ] || npm pack "three@$V" --silent > /dev/null
GOT=$(openssl dgst -sha512 -binary "three-$V.tgz" | base64 -w0)
[ "$GOT" = "$SHA" ] || { echo "three-$V.tgz: SHA-512 differs from the one this port was made from" >&2; exit 1; }
mkdir -p node_modules/three && tar -xzf "three-$V.tgz" -C node_modules/three --strip-components=1 package/build package/examples/jsm package/package.json package/LICENSE
echo "out/ref/node_modules/three"
