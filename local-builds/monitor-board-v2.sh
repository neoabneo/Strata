#!/usr/bin/env bash
# monitor-board-v2.sh - install the forked Monitor into the installed Strata terminal 0.1.54 on this box.
#
# What it changes over v1: the board reader now publishes every header the controller steers - the card's HDD1
# header plus SYS1/SYS2/SYS3 (matched by name, since the two towers index them differently) with each one's RPM,
# asked gear, reported gear and its firmware nominal RPM band - and the Monitor gets a tile for each of the three.
# v1's changes (CPU / DIMM / ambient temperatures, the card-header fan, and the gap-aware sparkline fill) are
# already installed on this box and are carried by these files.
#
# Guarded: refuses unless the three installed files are exactly what the fork's Monitor branch is built on
# (terminal 0.1.54 plus the v1 patch); backs all three up first; puts them back if the new telemetry.py does not
# compile.
set -Eeuo pipefail

T="/home/nw/.local/share/strata/terminal/0.1.54"
SRC="/home/nw/strata-monitor-board-v2"
PY="$T/python/bin/python3.12"
EXPECT_TELEMETRY=a80859ded19e5a9ea4add95f8ad641aa      # terminal 0.1.54 + monitor-board-v1
EXPECT_APPJS=518967804ac7787a4c6607a5b496684a          # terminal 0.1.54 + monitor-board-v1
EXPECT_INDEX=313b85c7a86f63d7e6de90ea3a6995ac          # terminal 0.1.54 + the card-list comment
STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="/home/nw/strata-monitor-board-backup-$STAMP"

fail() { echo "ABORT: $*" >&2; exit 1; }

for f in telemetry.py app.js index.html; do
    [ -f "$SRC/$f" ] || fail "$SRC/$f not staged"
done
[ -f "$T/serve/telemetry.py" ] || fail "no installed telemetry.py at $T/serve"
[ -f "$T/serve/web/app.js" ] || fail "no installed app.js at $T/serve/web"
[ -f "$T/serve/web/index.html" ] || fail "no installed index.html at $T/serve/web"

md_t=$(md5sum "$T/serve/telemetry.py" | cut -d" " -f1)
md_a=$(md5sum "$T/serve/web/app.js" | cut -d" " -f1)
md_i=$(md5sum "$T/serve/web/index.html" | cut -d" " -f1)
echo "installed  telemetry.py md5 $md_t"
echo "installed  app.js        md5 $md_a"
echo "installed  index.html    md5 $md_i"

[ "$md_t" = "$EXPECT_TELEMETRY" ] || fail "installed telemetry.py is not the build this patch is written on"
[ "$md_a" = "$EXPECT_APPJS" ] || fail "installed app.js is not the build this patch is written on"
[ "$md_i" = "$EXPECT_INDEX" ] || fail "installed index.html is not the build this patch is written on"

mkdir -p "$BACKUP"
cp -a "$T/serve/telemetry.py" "$BACKUP/telemetry.py"
cp -a "$T/serve/web/app.js" "$BACKUP/app.js"
cp -a "$T/serve/web/index.html" "$BACKUP/index.html"
echo "backed up all three to $BACKUP"

restore() {
    cp -a "$BACKUP/telemetry.py" "$T/serve/telemetry.py"
    cp -a "$BACKUP/app.js" "$T/serve/web/app.js"
    cp -a "$BACKUP/index.html" "$T/serve/web/index.html"
    rm -f "$T/serve/__pycache__/telemetry.cpython-312.pyc"
}

cp -a "$SRC/telemetry.py" "$T/serve/telemetry.py"
cp -a "$SRC/app.js" "$T/serve/web/app.js"
cp -a "$SRC/index.html" "$T/serve/web/index.html"

if ! "$PY" -m py_compile "$T/serve/telemetry.py"; then
    echo "the new telemetry.py did not compile; putting the originals back" >&2
    restore
    fail "py_compile"
fi
rm -f "$T/serve/__pycache__/telemetry.cpython-312.pyc"

echo "installed  telemetry.py md5 $(md5sum "$T/serve/telemetry.py" | cut -d" " -f1)"
echo "installed  app.js        md5 $(md5sum "$T/serve/web/app.js" | cut -d" " -f1)"
echo "installed  index.html    md5 $(md5sum "$T/serve/web/index.html" | cut -d" " -f1)"
echo "app.js and index.html are read from disk per request: a browser reload shows them.  telemetry.py is imported"
echo "when the server starts, so the new board series need a restart of the instance."
