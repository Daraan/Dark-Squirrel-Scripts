#!/usr/bin/env bash
# Build a vanilla Squirrel 3.2 interpreter (pinned to tag v3.2, same as tools/sqtest/build_sq.sh) into tools/dstest/.build/ (gitignored).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD="$HERE/.build"

if [ -x "$BUILD/sq" ]; then
	echo "sq already built: $BUILD/sq"
	exit 0
fi

for tool in git make g++; do
	command -v "$tool" >/dev/null || { echo "[dstest] '$tool' not found. Building sq needs git, make and g++ (Linux/WSL: apt install build-essential git)." >&2; exit 1; }
done

mkdir -p "$BUILD"
SRC="$BUILD/squirrel-src"
if [ ! -d "$SRC" ]; then
	git clone --depth 1 --branch v3.2 https://github.com/albertodemichelis/squirrel.git "$SRC"
fi
make -C "$SRC" sq32 >/dev/null 2>&1 || make -C "$SRC" >/dev/null
cp "$SRC/bin/sq" "$BUILD/sq"
echo "built: $BUILD/sq"
"$BUILD/sq" -v || true
