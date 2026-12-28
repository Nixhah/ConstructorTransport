#!/bin/bash
# Usage: tests/run.sh OUT_DIR ["Map Name"] [extra modoption lines, e.g. "beta_tractorbeam=1;"]
# Runs the widget and tests/guard_test.lua in BAR's headless engine and prints the results.
# The BAR data folder is only read: its content is symlinked and the engine is isolated in OUT_DIR/.data.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
bar=${BAR_DATA:-$HOME/.var/app/info.beyondallreason.bar/data}
engine=$(ls -d "$bar"/engine/recoil_* | sort | tail -1)
game=${BAR_GAME:-$(zcat "$bar"/rapid/*/byar/versions.gz | sed -n 's/^byar:test,[^,]*,[^,]*,//p')}
mkdir -p "$1"; out=$(cd "$1" && pwd)
map=${2:-All That Glitters v2.2.3}
if pgrep -x spring-headless > /dev/null; then echo "another headless engine is running, not enough memory for two"; exit 3; fi
data=$out/.data; mkdir -p "$data/cache" "$out/LuaUI/Widgets" "$out/LuaUI/Config"
for d in packages pool maps rapid; do ln -sfn "$bar/$d" "$data/$d"; done
for d in base AI; do ln -sfn "$engine/$d" "$data/$d"; done
rm -f "$out"/LuaUI/Config/guard_test.txt
# FACTION=cor or leg tests that side's units; SPEED=60 delays orders by more game time, like a slow connection
case ${FACTION:-arm} in arm) air=armatlas ;; cor) air=corvalk ;; leg) air=leglts ;; esac
sed -e "s/armatlas/$air/g; s/arm\(ck\|cv\|win\)\b/${FACTION:-arm}\1/g; s/^local SPEED = .*/local SPEED = ${SPEED:-15}/" \
  "$here/guard_test.lua" > "$out/LuaUI/Widgets/guard_test.lua"
cp "${WIDGET:-$here/../unit_transport_guard_constructor.lua}" "$out/LuaUI/Widgets/unit_transport_guard_constructor.lua"
cat > "$out/script.txt" <<X
[game]
{
gametype=$game;
mapname=$map;
ishost=1;
hostip=127.0.0.1;
hostport=0;
myplayername=probe;
startpostype=1;
[player0] { name=probe; team=0; }
[ai0] { name=n; shortname=NullAI; team=1; host=0; }
[team0] { teamleader=0; allyteam=0; side=Armada; }
[team1] { teamleader=0; allyteam=1; side=Armada; }
[allyteam0] { numallies=0; }
[allyteam1] { numallies=0; }
[modoptions]
{
startmetal=10000;
startenergy=10000;
startmetalstorage=20000;
startenergystorage=20000;
${3:-}
}
}
X
cd "$out"
timeout "${TEST_TIMEOUT:-300}" "$engine/spring-headless" --isolation --isolation-dir "$data" --write-dir "$out" "$out/script.txt" > out.log 2>&1 || echo "engine exit $?"
cat LuaUI/Config/guard_test.txt || true
grep -n -i 'error.*\(guard_test\|transport_guard\)\|\(guard_test\|transport_guard\).*\(error\|\]:\)' out.log | head -20 || true
