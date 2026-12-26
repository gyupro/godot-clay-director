#!/usr/bin/env bash
# Builds the compiled part of the movement and puts it where Godot finds it: bash native/build.sh      needs Rust (https://rustup.rs)
# License: AGPL-3.0-or-later (godot_clay).
set -euo pipefail
cd "$(dirname "$0")/clay_rs"
# the library is handed out: no folder names of this computer in it, and on Windows nothing that has to be installed first (VCRUNTIME140.dll)
here="$PWD"; crates="${CARGO_HOME:-$HOME/.cargo}"; flags=()
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) here="$(cygpath -w "$here")"; crates="$(cygpath -w "$crates")"; flags=(-C target-feature=+crt-static -C link-arg=/PDBALTPATH:%_PDB%) ;; esac
export CARGO_ENCODED_RUSTFLAGS="$(IFS=$'\x1f'; set -- "--remap-path-prefix=$crates=cargo" "--remap-path-prefix=$here=clay_rs" ${CARGO_TARGET_DIR:+"--remap-path-prefix=$CARGO_TARGET_DIR=target"} "${flags[@]}"; printf %s "$*")"
cargo build --release "$@"
to=../../addons/godot_clay/native; out="${CARGO_TARGET_DIR:-target}/release"
case "$(uname -s)" in
	MINGW*|MSYS*|CYGWIN*) from=clay_rs.dll; name=clay_rs.windows.x86_64.dll ;;
	Darwin) from=libclay_rs.dylib; name=libclay_rs.macos.dylib ;;
	*) from=libclay_rs.so; name="libclay_rs.linux.$(uname -m | sed 's/aarch64/arm64/').so" ;;
esac
cp "$out/$from" "$to/$name.new"
# a library that Godot has open cannot be written over, only put aside
mv -f "$to/$name.new" "$to/$name" 2>/dev/null || { mkdir -p ../../out; mv "$to/$name" "../../out/$name.$$" && mv "$to/$name.new" "$to/$name"; }
# which sources it was made from: tools and tests can tell an old library
sources="$(cat src/*.rs Cargo.toml Cargo.lock | tr -d '\r' | sha256sum | cut -d' ' -f1)"; touch ../built.txt
{ grep -v "^$name " ../built.txt || true; echo "$name $sources"; } | sort > ../built.new && mv ../built.new ../built.txt
echo "$to/$name: $(($(wc -c < "$to/$name") / 1024)) kB"
