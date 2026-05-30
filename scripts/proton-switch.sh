#!/usr/bin/env bash
#
# Quick Proton version switcher.
#
# Usage:
#   ./scripts/proton-switch.sh          — show current version + available versions
#   ./scripts/proton-switch.sh <version> — set active version and restart
#
# Reads/writes FS25_PROTON_VERSION in .env.
# Requires docker compose to be running.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$PROJECT_DIR/.env"
COMPOSE="${COMPOSE:-docker compose}"

log()  { printf '\033[1;36m[proton-switch]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[proton-switch]\033[0m %s\n' "$*" >&2; exit 1; }

# Load current env
if [[ -f "$ENV_FILE" ]]; then
    set -a
    source "$ENV_FILE"
    set +a
fi

PROTON_DIR="$PROJECT_DIR/proton"

# Available versions on disk
available=()
for d in "$PROTON_DIR"/GE-Proton* "$PROTON_DIR"/proton-*; do
    [[ -d "$d" && -x "$d/proton" ]] && available+=("$(basename "$d")")
done

# Sort and deduplicate
IFS=$'\n' available=($(printf '%s\n' "${available[@]}" | sort -V)); unset IFS

current="${FS25_PROTON_VERSION:-}"

if [[ $# -eq 0 ]]; then
    echo "Available Proton versions (on disk):"
    for v in "${available[@]}"; do
        if [[ "$v" == "$current" ]]; then
            echo "  * $v  (active)"
        else
            echo "    $v"
        fi
    done
    echo ""
    echo "Current: FS25_PROTON_VERSION=${current:-<auto-pick>}"
    echo ""
    echo "Usage: $0 <version>  — switch and restart"
    exit 0
fi

target="$1"

# Validate target exists on disk
found=0
for v in "${available[@]}"; do
    if [[ "$v" == "$target" ]]; then
        found=1
        break
    fi
done

if [[ $found -eq 0 ]]; then
    die "version '$target' not found on disk. Available: ${available[*]}"
fi

# Update .env
if grep -q '^FS25_PROTON_VERSION=' "$ENV_FILE"; then
    sed -i "s/^FS25_PROTON_VERSION=.*/FS25_PROTON_VERSION=$target/" "$ENV_FILE"
else
    echo "FS25_PROTON_VERSION=$target" >> "$ENV_FILE"
fi

log "switched to $target"
log "restarting container..."
$COMPOSE -f "$PROJECT_DIR/docker-compose.yml" up -d --force-recreate fs25-linux novnc
