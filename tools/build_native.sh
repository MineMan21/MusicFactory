#!/usr/bin/env bash
# Rebuilds the C++ add-on for one platform: tools/build_native.sh linux|windows
# Only needed after changing native/. The built files are kept in bin/.
# Needs git, scons and g++ (for windows: g++-mingw-w64-x86-64).
set -euo pipefail
platform="${1:?usage: build_native.sh linux|windows}"
commit=7d69bf214ce5f4bd2a75ce9047f606bdd536e679
root="$(cd "$(dirname "$0")/.." && pwd)"
export GODOT_CPP="${GODOT_CPP:-$root/native/godot-cpp}"
if [ ! -d "$GODOT_CPP" ]; then
	git init -q "$GODOT_CPP"
	git -C "$GODOT_CPP" fetch -q --depth 1 https://github.com/godotengine/godot-cpp "$commit"
	git -C "$GODOT_CPP" checkout -q FETCH_HEAD
fi
cd "$root/native"
args=("platform=$platform")
[ "$platform" = windows ] && args+=(use_mingw=yes)
scons -j"${JOBS:-$(nproc)}" "${args[@]}"
