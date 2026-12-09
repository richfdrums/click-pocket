#!/bin/sh
# convert-samples.sh -- turn ClickPocket's ALAC CAF kit into PCM WAV.
#
# ztcl 1.0.0-beta.14 loads WAV only (see samples-check.tcl), and every built-in
# sound in the app ships as a 16-bit ALAC CAF. The conversion is lossless:
# ALAC is Apple Lossless, and `-d LEI16` writes 16-bit little-endian PCM, the
# same depth the CAF holds.
#
#   ./prototype/ztk/convert-samples.sh                     # -> build/samples-wav
#   ./prototype/ztk/convert-samples.sh SRC DST
#
# Needs macOS `afconvert` (part of the OS). Nothing here is committed as a
# binary; the WAVs are a build product.

set -eu

src=${1:-ClickPocket/Sounds/Samples}
dst=${2:-build/samples-wav}

if [ ! -d "$src" ]; then
    echo "no sample folder: $src" >&2
    exit 1
fi
if ! command -v afconvert >/dev/null 2>&1; then
    echo "afconvert not found (macOS only)" >&2
    exit 1
fi

mkdir -p "$dst"
count=0
for caf in "$src"/*.caf; do
    [ -e "$caf" ] || continue
    name=$(basename "$caf" .caf)
    afconvert -f WAVE -d LEI16 -c 1 "$caf" "$dst/$name.wav"
    count=$((count + 1))
done

echo "$count files -> $dst"
du -sh "$dst"
