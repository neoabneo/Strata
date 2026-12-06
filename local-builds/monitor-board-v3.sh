#!/usr/bin/env bash
# monitor-board-v3.sh - install the forked Monitor over an installed Strata Terminal on either box.
#
# What v3 adds over v2: the CPU header's fan (both towers publish it at index 0), and one CPU temperature shared by
# the CPU temp tile and its own chart - the tile used to show the hottest reading while the chart drew only the SMM
# one, which on the T3610 (SMM 24, alt 32) read as a contradiction.
#
# Guarded: each box has a recorded baseline (the exact files this patch was written against), read from that box
# before it was written.  All three installed files are backed up first; if the new telemetry.py does not compile,
# the backups go back and the stale bytecode is dropped.
set -Eeuo pipefail

T="/home/nw/.local/share/strata/terminal/0.1.54"
SRC="/home/nw/strata-monitor-board-v3"
PY="$T/python/bin/python3.12"
STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="/home/nw/strata-monitor-board-backup-$STAMP"

fail() { echo "ABORT: $*" >&2; exit 1; }

case "$(hostname)" in
    3610)
        EXPECT_TELEMETRY=20211636300c3a9450fd6e2b86b35b16   # this box's v1 board patch
        EXPECT_APPJS=9740f66b513c304b0645adb607d918a1       # this box's v1 board patch
        EXPECT_INDEX=5b3a3a02960a50ade9c288c5c2a6baac       # upstream 0.1.54, never touched here
        ;;
    5810)
        EXPECT_TELEMETRY=40ec99c288247f6a1688191aebb90ade   # the v2 install
        EXPECT_APPJS=22c43088b8ccc1205048b61e9d7828ec       # the v2 install
        EXPECT_INDEX=d4c3f49b2752ebbf6d3d3aa2e27f796e       # the v2 install
        ;;
    *)
        fail "no recorded baseline for $(hostname)"
        ;;
esac

for f in telemetry.py web/app.js web/index.html; do
    [ -f "$SRC/$f" ] || fail "$SRC/$f not staged"
    [ -f "$T/serve/$f" ] || fail "no installed $f at $T/serve"
done

md() { md5sum "$1" | cut -d" " -f1; }

got_t=$(md "$T/serve/telemetry.py")
got_a=$(md "$T/serve/web/app.js")
got_i=$(md "$T/serve/web/index.html")
echo "installed  telemetry.py md5 $got_t"
echo "installed  app.js        md5 $got_a"
echo "installed  index.html    md5 $got_i"

[ "$got_t" = "$EXPECT_TELEMETRY" ] || fail "installed telemetry.py is not the build this patch was written against"
[ "$got_a" = "$EXPECT_APPJS" ] || fail "installed app.js is not the build this patch was written against"
[ "$got_i" = "$EXPECT_INDEX" ] || fail "installed index.html is not the build this patch was written against"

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
cp -a "$SRC/web/app.js" "$T/serve/web/app.js"
cp -a "$SRC/web/index.html" "$T/serve/web/index.html"

if ! "$PY" -m py_compile "$T/serve/telemetry.py"; then
    echo "the new telemetry.py did not compile; putting the originals back" >&2
    restore
    fail "py_compile"
fi
rm -f "$T/serve/__pycache__/telemetry.cpython-312.pyc"

echo "installed  telemetry.py md5 $(md "$T/serve/telemetry.py")"
echo "installed  app.js        md5 $(md "$T/serve/web/app.js")"
echo "installed  index.html    md5 $(md "$T/serve/web/index.html")"
echo "staged     telemetry.py md5 $(md "$SRC/telemetry.py")"
echo "staged     app.js        md5 $(md "$SRC/web/app.js")"
echo "staged     index.html    md5 $(md "$SRC/web/index.html")"
echo "backup     $BACKUP"
echo "app.js and index.html are read from disk per request: a browser reload shows them.  telemetry.py is imported"
echo "when the server starts, so the board readings need an instance restart."
