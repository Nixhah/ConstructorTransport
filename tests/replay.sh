#!/bin/bash
# Usage: tests/replay.sh OUT_DIR REPLAY.sdfz
# Plays a replay headless with tests/replay_log.lua. Needs the engine, game version and map it was made with.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
bar=${BAR_DATA:-$HOME/.var/app/info.beyondallreason.bar/data}
engine=$(ls -d "$bar"/engine/recoil_* | sort | tail -1)
if pgrep -x spring-headless > /dev/null; then echo "another headless engine is running"; exit 3; fi
mkdir -p "$1"; out=$(cd "$1" && pwd)
data=$out/.data; mkdir -p "$data/cache" "$out/LuaUI/Widgets" "$out/LuaUI/Config"
for d in packages pool maps rapid; do ln -sfn "$bar/$d" "$data/$d"; done
for d in base AI; do ln -sfn "$engine/$d" "$data/$d"; done
cp "$here/replay_log.lua" "$out/LuaUI/Widgets/"; cp "$2" "$out/replay.sdfz"
cd "$out"; timeout "${TEST_TIMEOUT:-100}" "$engine/spring-headless" --isolation --isolation-dir "$data" --write-dir "$out" "$out/replay.sdfz" > out.log 2>&1 || true
cat LuaUI/Config/replay_log.txt
