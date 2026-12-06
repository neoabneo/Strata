#!/usr/bin/env bash
# monitor-board-v1.sh - install the forked Monitor into the installed Strata terminal 0.1.54 on this box.
#
# What it changes: serve/telemetry.py (the board reader: CPU / DIMM / ambient temperature and the card-header
# fan RPM, read from the fan controller's own state file) and serve/web/app.js (the four cards, and a sparkline
# whose fill closes per stretch of samples so a gap in the series has nothing under it).
#
# Guarded: refuses unless the two installed files are exactly the upstream 0.1.54 build this patch was written
# against; backs both up first; puts them back if the new telemetry.py does not compile.
set -Eeuo pipefail

T="/home/nw/.local/share/strata/terminal/0.1.54"
SRC="/home/nw/strata-monitor-board-v1"
PY="$T/python/bin/python3.12"
EXPECT_TELEMETRY=817374d0248650ea85135349d612eda6      # upstream 0.1.54 serve/telemetry.py
EXPECT_APPJS=9fed14d16fa6aa72e0f6c8b98f7f8d15          # upstream 0.1.54 serve/web/app.js
STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="/home/nw/strata-monitor-board-backup-$STAMP"

fail() { echo "ABORT: $*" >&2; exit 1; }

[ -f "$SRC/telemetry.py" ] || fail "$SRC/telemetry.py not staged"
[ -f "$SRC/app.js" ] || fail "$SRC/app.js not staged"
[ -f "$T/serve/telemetry.py" ] || fail "no installed telemetry.py at $T/serve"
[ -f "$T/serve/web/app.js" ] || fail "no installed app.js at $T/serve/web"

md_t=$(md5sum "$T/serve/telemetry.py" | cut -d" " -f1)
md_a=$(md5sum "$T/serve/web/app.js" | cut -d" " -f1)
echo "installed  telemetry.py md5 $md_t"
echo "installed  app.js        md5 $md_a"

[ "$md_t" = "$EXPECT_TELEMETRY" ] || fail "installed telemetry.py is not the 0.1.54 build this patch was written against"
[ "$md_a" = "$EXPECT_APPJS" ] || fail "installed app.js is not the 0.1.54 build this patch was written against"

mkdir -p "$BACKUP"
cp -a "$T/serve/telemetry.py" "$BACKUP/telemetry.py"
cp -a "$T/serve/web/app.js" "$BACKUP/app.js"
echo "backed up both files to $BACKUP"

cp -a "$SRC/telemetry.py" "$T/serve/telemetry.py"
cp -a "$SRC/app.js" "$T/serve/web/app.js"

if ! "$PY" -m py_compile "$T/serve/telemetry.py"; then
    echo "the new telemetry.py did not compile; putting the originals back" >&2
    cp -a "$BACKUP/telemetry.py" "$T/serve/telemetry.py"
    cp -a "$BACKUP/app.js" "$T/serve/web/app.js"
    rm -f "$T/serve/__pycache__/telemetry.cpython-312.pyc"
    fail "py_compile"
fi
rm -f "$T/serve/__pycache__/telemetry.cpython-312.pyc"

echo "installed  telemetry.py md5 $(md5sum "$T/serve/telemetry.py" | cut -d" " -f1)"
echo "installed  app.js        md5 $(md5sum "$T/serve/web/app.js" | cut -d" " -f1)"
echo "staged     telemetry.py md5 $(md5sum "$SRC/telemetry.py" | cut -d" " -f1)"
echo "staged     app.js        md5 $(md5sum "$SRC/app.js" | cut -d" " -f1)"
echo "app.js is read from disk per request: a browser reload shows it.  telemetry.py is imported when the"
echo "server starts, so the board readings need a restart (start-strata.sh carries --restart)."
