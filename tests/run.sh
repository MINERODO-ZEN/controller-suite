#!/bin/bash
# run.sh <test.lua> <maxplayers> [extra game args]: installs the addon and module, runs a shared test script, prints its log, uninstalls.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); R=${GMOD:?set GMOD to the GarrysMod folder}; G=$R/garrysmod
T=$HERE/$1; N=$2; shift 2
A=$G/addons/consuite_test_copy; B=$G/addons/consuite_test_toolgun; DLL=$G/lua/bin/gmcl_consuite_win64.dll; OUT=$G/data/consuite_test.txt
tasklist | grep -qiE 'gmod(_win64)?\.exe' && { echo "GMod is already running"; exit 1; }
BAK=$(mktemp -d); cp "$G/cfg/config.cfg" "$G/cfg/client.vdf" "$BAK/" || exit 1
HAD_DLL=0; [ -e "$DLL" ] && { HAD_DLL=1; cp "$DLL" "$BAK/"; }
mkdir -p "$A/lua/autorun" "$G/lua/bin"
HAD_FAV=0; [ -e "$G/data/advancedtoolgun" ] && HAD_FAV=1
TOOLGUN=${TOOLGUN:-$HERE/../comp/tools/advanced_toolgun_hotbar_2806571951} # tests run without Workshop addons
[ -d "$TOOLGUN" ] && cp -r "$TOOLGUN" "$B" || echo "Advanced Toolgun not found, toolgun checks will fail"
[ -e "$G/addons/consuite" ] || cp -r "$HERE/../addon/lua" "$A/" # install.ps1 links addons/consuite to the source folder
{ grep -q "^start( run )" "$T" && cat "$HERE/common.lua"; cat "$T"; } > "$A/lua/autorun/consuite_test.lua"
cp "$HERE/../module/build/gmcl_consuite_win64.dll" "$DLL"; rm -f "$OUT"
cd "$R"; start=$SECONDS
./gmod_win64.exe -game garrysmod -novid -noworkshop +sv_lan 1 +maxplayers $N +gamemode sandbox +map gm_construct "$@" >/dev/null 2>&1 &
P=$!
while [ $((SECONDS-start)) -lt 75 ] && kill -0 $P 2>/dev/null; do grep -q '^DONE' "$OUT" 2>/dev/null && break; sleep 0.5; done
kill -0 $P 2>/dev/null && ALIVE=yes || ALIVE=no
W=$(cat /proc/$P/winpid 2>/dev/null); [ -n "$W" ] && taskkill //F //PID $W >/dev/null; wait $P 2>/dev/null; sleep 1
cat "$OUT" 2>/dev/null || echo "no test output"
echo "elapsed $((SECONDS-start))s, game alive at end: $ALIVE"
rm -rf "$A" "$B"; [ $HAD_FAV = 0 ] && rm -rf "$G/data/advancedtoolgun"; rm -f "$DLL" "$OUT"; [ $HAD_DLL = 1 ] && cp "$BAK/gmcl_consuite_win64.dll" "$DLL"
cp "$BAK/config.cfg" "$BAK/client.vdf" "$G/cfg/"; rm -rf "$BAK"
