#!/usr/bin/env bash
# Run tools/bot_floor_test.lua on many floors in parallel (one per core) and print the RESULT lines in floor order.
# Usage: [SEEDS=n] tools/bot_floors.sh [first] [last]   (n runs per floor, Coin/Start delayed 0,7,14.. frames; MAME via $MAME)
MAME="${MAME:-C:/Users/tbend/mame/mame-bin/mame.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd -W 2>/dev/null || pwd)"
first="${1:-1}"; last="${2:-58}"
run() { FLOOR=${1%/*} DELAY=${1#*/} "$MAME" todruaga -rompath "$ROOT" -video none -sound none -nothrottle -skip_gameinfo \
        -autoboot_script "$ROOT/tools/bot_floor_test.lua" 2>/dev/null | grep '^RESULT'; }
export -f run; export MAME ROOT
for f in $(seq "$first" "$last"); do for d in $(seq 0 $(( ${SEEDS:-1} - 1 ))); do echo "$f/$((d * 7))"; done; done | xargs -P "$(nproc)" -I{} bash -c 'run {}' | sort -V -k2,2
