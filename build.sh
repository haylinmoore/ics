#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$SCRIPT_DIR/out"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

for src in "$SCRIPT_DIR"/sources/*.sh; do
    [ -f "$src" ] || continue
    echo "Running $(basename "$src")..."
    bash "$src" "$OUT_DIR"
done

echo "Build complete. Output in $OUT_DIR/"
ls -l "$OUT_DIR"
