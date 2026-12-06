#!/usr/bin/env bash
# monitor-board-v4.sh - put the v4 fan sub-lines onto both boxes.  Only serve/web/app.js changes.
#
# What v4 fixes: measured against the real /metrics payloads of both towers, the five fan tiles' sub-lines needed
# 389-467 px in a 283 px tile, so each wrapped to two lines and made its whole grid row 185 px against the other
# eleven cards' 167.  v4 keeps every fact and shortens the sentence: owner is `law` or `BIOS`, and the gear readback
# is spelled out only where it disagrees with what was asked (`low -> high`), which is the case worth seeing.
# Re-measured after the change: 16 cards at one height (167 px), one line each, at a 713 px viewport.
#
# Guarded: the recorded baseline is the v3 install, which is byte-identical on the two boxes, so the guard also
# proves nothing else has drifted under it.
set -Eeuo pipefail

T="/home/nw/.local/share/strata/terminal/0.1.54"
SRC="/home/nw/strata-monitor-board-v4"
STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="/home/nw/strata-monitor-board-backup-$STAMP"

EXPECT_TELEMETRY=e0d248cb000412f671ed0b9d619ae877   # the v3 install
EXPECT_APPJS=2ce2935b93b40b17dbc2225635424ff7       # the v3 install
EXPECT_INDEX=dee208a17bc2139d2bbe1b708a62aa52       # the v3 install

fail() { echo "ABORT: $*" >&2; exit 1; }

[ -f "$SRC/web/app.js" ] || fail "$SRC/web/app.js not staged"
for f in telemetry.py web/app.js web/index.html; do
    [ -f "$T/serve/$f" ] || fail "no installed $f at $T/serve"
done

md() { md5sum "$1" | cut -d" " -f1; }

got_t=$(md "$T/serve/telemetry.py")
got_a=$(md "$T/serve/web/app.js")
got_i=$(md "$T/serve/web/index.html")
echo "installed  telemetry.py md5 $got_t"
echo "installed  app.js        md5 $got_a"
echo "installed  index.html    md5 $got_i"

[ "$got_t" = "$EXPECT_TELEMETRY" ] || fail "installed telemetry.py is not the v3 build this patch sits on"
[ "$got_a" = "$EXPECT_APPJS" ] || fail "installed app.js is not the v3 build this patch replaces"
[ "$got_i" = "$EXPECT_INDEX" ] || fail "installed index.html is not the v3 build"

mkdir -p "$BACKUP"
cp -a "$T/serve/web/app.js" "$BACKUP/app.js"
echo "backed up app.js to $BACKUP"

cp -a "$SRC/web/app.js" "$T/serve/web/app.js"

if [ "$(md "$T/serve/web/app.js")" != "$(md "$SRC/web/app.js")" ]; then
    cp -a "$BACKUP/app.js" "$T/serve/web/app.js"
    fail "the installed app.js does not match the staged one; the backup is back in place"
fi

echo "installed  app.js md5 $(md "$T/serve/web/app.js")"
echo "staged     app.js md5 $(md "$SRC/web/app.js")"
echo "backup     $BACKUP"
echo "telemetry.py is untouched, so no instance restart is needed: app.js is read from disk per request and a browser"
echo "reload shows the new sub-lines."
