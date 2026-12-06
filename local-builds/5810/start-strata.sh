#!/usr/bin/env bash
set -Eeuo pipefail

STRATA="$HOME/.local/bin/strata"
MODEL_PATH="/home/nw/models/IQ3_XXS"

if [[ ! -x "$STRATA" ]]; then
    echo "ERROR: Strata executable not found: $STRATA"
    exit 1
fi

if [[ ! -d "$MODEL_PATH" ]]; then
    echo "ERROR: Model directory not found: $MODEL_PATH"
    exit 1
fi

echo "Starting Strata with Vision on CPU..."

"$STRATA" launch \
    --model-path "$MODEL_PATH" \
    --gpu 1 \
    --context 200k \
    --vision cpu \
    --mtp off \
    --access lan \
    --port 8080 \
    --restart
