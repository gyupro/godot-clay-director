#!/usr/bin/env bash
# Builds the compiled part of the movement and puts it where Godot finds it: bash native/build.sh      needs Rust (https://rustup.rs)
# License: AGPL-3.0-or-later (godot_clay).
set -euo pipefail
cd "$(dirname "$0")/clay_rs"; cargo build --release "$@"
to=../../addons/godot_clay/native; out="${CARGO_TARGET_DIR:-target}/release"
case "$(uname -s)" in
	MINGW*|MSYS*|CYGWIN*) from=clay_rs.dll; name=clay_rs.windows.x86_64.dll ;;
	Darwin) from=libclay_rs.dylib; name=libclay_rs.macos.dylib ;;
	*) from=libclay_rs.so; name="libclay_rs.linux.$(uname -m | sed 's/aarch64/arm64/').so" ;;
esac
cp "$out/$from" "$to/$name.new" && mv -f "$to/$name.new" "$to/$name"; echo "$to/$name: $(($(wc -c < "$to/$name") / 1024)) kB"
