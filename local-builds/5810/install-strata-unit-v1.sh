#!/usr/bin/env bash
# install-strata-unit-v1.sh - give the 5810 the same Strata boot entry the T3610 has.
#
# Run it as root: it writes /etc/systemd/system/, and start/enable need systemd.  What it does, in order:
# enumerate any unit already answering to the name, back up a unit file it is about to replace, install, reload,
# start the instance, and only then enable it at boot - a unit that failed to start should not become a boot job.
#
# The unit runs `strata runtime start`, which returns once the instance answers, so this script's own start step can
# sit waiting for the model to load (up to the unit's --wait ceiling).  Nothing here prints the instance's API key;
# the key lives in ~/.local/state/strata/launch/iq3_xxs-200k.json and is read by strata itself.
set -Eeuo pipefail

UNIT_NAME="strata-iq3.service"
UNIT="/etc/systemd/system/$UNIT_NAME"
SRC="/home/nw/strata-5810-unit-v1/strata-iq3.service"
PROFILE="launch-iq3_xxs-200k"
STAMP=$(date +%Y%m%d-%H%M%S)

fail() { echo "ABORT: $*" >&2; exit 1; }

[ "$(hostname)" = "5810" ] || fail "this unit is written for the 5810, not $(hostname)"
[ -f "$SRC" ] || fail "$SRC not staged"
[ -x /home/nw/.local/bin/strata ] || fail "no strata CLI at /home/nw/.local/bin/strata"
echo "units matching 'strata' before this install:"
systemctl list-unit-files | grep -i strata || echo "  none"

if [ -e "$UNIT" ]; then
    cp -a "$UNIT" "/home/nw/strata-unit-backup-$STAMP.service"
    echo "backed up the existing unit to /home/nw/strata-unit-backup-$STAMP.service"
else
    echo "no existing $UNIT_NAME; nothing to back up"
fi

install -m 644 "$SRC" "$UNIT"
echo "installed $UNIT md5 $(md5sum "$UNIT" | cut -d' ' -f1)"
echo "staged  $SRC md5 $(md5sum "$SRC" | cut -d' ' -f1)"

systemctl daemon-reload
systemctl start "$UNIT_NAME" || fail "systemctl start $UNIT_NAME"
echo "start ok"

systemctl is-active "$UNIT_NAME"
systemctl show "$UNIT_NAME" -p ExecMainStartTimestamp -p ExecMainStatus -p Result -p NRestarts
echo "listener on 8080:"
ss -ltn | grep 8080 || echo "  nothing listening yet"
echo "host log tail:"
tail -6 "/home/nw/.local/state/strata/runtime/$PROFILE.host.log" 2>/dev/null || echo "  no host log"

systemctl enable "$UNIT_NAME"
echo "is-enabled: $(systemctl is-enabled "$UNIT_NAME")"
echo "is-active:  $(systemctl is-active "$UNIT_NAME")"
echo "start-strata.sh still starts an instance the unit does not own; end it with end-strata.sh.  Once the unit owns"
echo "it, stop it with 'systemctl stop $UNIT_NAME'.  After a manual end-strata.sh the unit is still active, so"
echo "re-start needs 'systemctl restart $UNIT_NAME', not start."
