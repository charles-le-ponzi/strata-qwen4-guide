#!/usr/bin/env bash
# Launch Strata serve for Qwen4-35B-A3B (IQ3_XXS, 4 streams, 256k/slot).
# Adjust the three paths below to your install, then: chmod +x run-strata.sh && ./run-strata.sh
set -euo pipefail

# Where Strata is installed (contains control/serve/server.py and components/)
STRATA_DIR="${STRATA_DIR:-$HOME/.strata}"
# Where this config lives
CONFIG="$(cd "$(dirname "$0")" && pwd)/strata-qwen4-35b-a3b-iq3xxs-4streams.linux.json"
PORT=2345

# Kill nothing by pattern. To restart: find the PID owning $PORT, kill that PID + children, relaunch.
exec "$STRATA_DIR/control/python/bin/python" "$STRATA_DIR/control/serve/server.py" \
  --engine strata --config "$CONFIG" --port "$PORT"
