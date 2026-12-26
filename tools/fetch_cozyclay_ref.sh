#!/usr/bin/env bash
# tools/fetch_cozyclay_ref.sh — the CozyClay release the motion3 port is compared with (tests only), into out/ref/ (not committed).
# License of this script: AGPL-3.0-or-later (godot_clay). Nothing in the package is installed; tests import its files in Node.
set -euo pipefail
cd "$(dirname "$0")/.."
V=3.3.10; SHA="1CDuG6FnHLk1nJPvu1ZBL4mNYFE18sEOpm0RH5Cv02523S4JC6hJ4AueWtWLesMsUNuPZAO3l2tGAfl/TC0m3A=="
mkdir -p out/ref; : > out/.gdignore; cd out/ref
[ -d "cozyclay-$V/src" ] && { echo "out/ref/cozyclay-$V"; exit 0; }
[ -f "cozyclay-$V.tgz" ] || npm pack "cozyclay@$V" --silent > /dev/null
GOT=$(openssl dgst -sha512 -binary "cozyclay-$V.tgz" | base64 -w0)
[ "$GOT" = "$SHA" ] || { echo "cozyclay-$V.tgz: SHA-512 differs from the one this port was made from" >&2; exit 1; }
mkdir -p "cozyclay-$V" && tar -xzf "cozyclay-$V.tgz" -C "cozyclay-$V" --strip-components=1 package/src package/package.json package/LICENSE
echo "out/ref/cozyclay-$V"
