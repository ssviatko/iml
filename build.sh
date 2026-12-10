#!/usr/bin/env bash
# build.sh - build the whole IML suite from scratch: make clean, then every program,
# ROM image, the games (Iron Warren, Foundry Fall, Abyssal Salvage), the mouse programs
# (the demonstration and the sprite editor), the sound test and the sound editor, with
# one make job per available processor.
#
# usage: ./build.sh

set -euo pipefail

# run from the directory this script is in (the IML directory), wherever it's called from
cd "$(dirname "$0")"

# how many processors there are: nproc (Linux), then getconf, then sysctl (macOS, BSD)
jobs=$(nproc 2>/dev/null \
	|| getconf _NPROCESSORS_ONLN 2>/dev/null \
	|| sysctl -n hw.ncpu 2>/dev/null \
	|| echo 1)
if ! [[ "$jobs" =~ ^[0-9]+$ ]] || [ "$jobs" -lt 1 ]; then
	jobs=1
fi
echo "build.sh: building with $jobs parallel jobs"

echo "build.sh: make clean"
make clean

echo "build.sh: making the IML suite"
make -j"$jobs" all

echo "build.sh: making the games, the mouse programs, the sound test and the sound editor"
make -j"$jobs" warren mouse foundry abyssal audio

echo "build.sh: done"
