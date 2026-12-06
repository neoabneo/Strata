#!/usr/bin/env bash
# end-strata.sh - the stop half of start-strata.sh.
#
# `strata launch` names the instance it starts after the model and the context it was given, so this matches the pair
# by that profile name and not by a pid: a pid is stale the moment the launcher or the terminal holding it closes, and
# a reboot leaves the bookkeeping behind saying an instance is running when no process is.  `runtime stop` drains it -
# requests in flight are allowed to finish - and returns a stale entry to stopped as well.
set -Eeuo pipefail

STRATA="$HOME/.local/bin/strata"
PROFILE="launch-iq3_xxs-200k"

if [[ ! -x "$STRATA" ]]; then
    echo "ERROR: Strata executable not found: $STRATA"
    exit 1
fi

echo "Stopping Strata ($PROFILE)..."

"$STRATA" runtime status --profile "$PROFILE"
"$STRATA" runtime stop --profile "$PROFILE"
