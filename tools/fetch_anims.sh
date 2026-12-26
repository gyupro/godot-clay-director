#!/usr/bin/env bash
# tools/fetch_anims.sh — downloads the animation libraries the motion system plays (see THIRD_PARTY.md).
# License of this script: AGPL-3.0-or-later (godot_clay). The files it downloads are CC0 (Quaternius).
#   bash tools/fetch_anims.sh            download + unpack into assets_src/anim/ (not committed)
# Download only: no account, nothing is uploaded, nothing from the archives is executed. Each archive is checked
# against the SHA-256 recorded here before it is unpacked; a different file is refused (delete the line to accept it).
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=assets_src/anim
mkdir -p "$DEST"; : > assets_src/.gdignore
get() { # name url sha256
  local name="$1" url="$2" want="$3" zip="$DEST/$1.zip"
  if [ ! -f "$zip" ]; then
    echo "downloading $name"
    curl -fL --retry 3 -A "godot_clay-fetch" -o "$zip.part" "$url"
    mv "$zip.part" "$zip"
  fi
  local have; have="$(sha256sum "$zip" | cut -d' ' -f1)"
  if [ -n "$want" ] && [ "$have" != "$want" ]; then echo "fetch_anims: $zip has SHA-256 $have, expected $want" >&2; exit 1; fi
  echo "$name  $have"
  rm -rf "${DEST:?}/$name"; mkdir -p "$DEST/$name"
  unzip -q -o "$zip" -d "$DEST/$name"
}
get quaternius_ual1 "https://opengameart.org/sites/default/files/universal_animation_librarystandard.zip" "18ff1a7215f4852b320203e8aaf02a1578b5c8eef9027fbaedfcedc7b85a3ac2"
get quaternius_ual2 "https://opengameart.org/sites/default/files/universal_animation_library_2standard.zip" "ec0e40d6d78fe9aaad59e322f40865a8675c22f0745e291622e54520391a9217"
find "$DEST" -iname "*.glb" -o -iname "*.fbx" -o -iname "*.gltf" | sort
