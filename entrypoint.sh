#!/usr/bin/env bash
#
# FS25 Steam Dedicated Server — container entrypoint.
#
# Dispatches on the first argument:
#   init               download GE-Proton to /data/proton (if not present)
#   steamcmd-download  download/update FS25 via steamcmd then exit
#   server             default: init-if-needed, download-if-needed, run server
#   shell              drop to interactive bash (debug)
#
# Designed so each step is idempotent and the persistent volumes hold all
# state. Re-running the container with the same volumes resumes cleanly.

set -euo pipefail

MODE="${1:-server}"

log()  { printf '\033[1;36m[entrypoint]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[entrypoint]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[entrypoint]\033[0m %s\n' "$*" >&2; exit 1; }

SCRIPTS_DIR=/usr/local/bin/scripts

case "$MODE" in
    init)
        "$SCRIPTS_DIR/init-proton.sh"
        ;;
    steamcmd-download)
        "$SCRIPTS_DIR/steamcmd-download.sh"
        ;;
    server)
        "$SCRIPTS_DIR/init-proton.sh"
        # Skip steamcmd-download if game files already exist
        if [[ ! -f "$STEAM_INSTALL_DIR/x64/FarmingSimulator2025Game.exe" ]]; then
            "$SCRIPTS_DIR/steamcmd-download.sh"
        else
            log "Game files already exist, skipping steamcmd download"
        fi
        exec "$SCRIPTS_DIR/run-server.sh"
        ;;
    shell)
        exec /bin/bash
        ;;
    *)
        die "unknown mode: $MODE (expected: init | steamcmd-download | server | shell)"
        ;;
esac
