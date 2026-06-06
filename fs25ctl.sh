#!/usr/bin/env bash
#
# Small operator wrapper for the FS25 dedicated server stack.

set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

COMPOSE="${COMPOSE:-docker compose}"
PROJECT_DIR="$(pwd)"
BACKUP_DIR="$PROJECT_DIR/backups"

log()  { printf '\033[1;36m[fs25ctl]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[fs25ctl]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[fs25ctl]\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage: ./fs25ctl.sh <command>

Commands:
  init       Create local directories and .env from .env.example if missing
  preseed    Run the one-time SteamCMD credential preseed
  build      Build the fs25-linux image
  up         Start fs25-linux and noVNC
  down       Stop the stack
  restart    Recreate the running stack
  logs       Follow fs25-linux logs
  shell      Open a shell in the running fs25-linux container
  update     Run SteamCMD update, then recreate the stack
  validate   Run SteamCMD update with +validate, then recreate the stack
  verify     Check Steam bridge, auth cache, process state, logs, and ports
  backup     Archive savegame/ and mods/ into backups/

EOF
}

require_docker() {
    command -v docker >/dev/null || die "docker not found in PATH"
    docker info >/dev/null 2>&1 || die "docker daemon unreachable"
}

init_project() {
    mkdir -p game savegame mods steamcmd-config logs proton proton_pfx steam-client novnc "$BACKUP_DIR"
    if [[ ! -f .env ]]; then
        cp .env.example .env
        log "created .env from .env.example"
    fi
    log "local runtime directories are ready"
}

backup_data() {
    mkdir -p "$BACKUP_DIR"
    stamp="$(date +%Y%m%d-%H%M%S)"
    out="$BACKUP_DIR/fs25-save-mods-$stamp.tar.gz"
    tar -czf "$out" savegame mods
    log "wrote $out"
}

latest_game_log() {
    find "$PROJECT_DIR/proton_pfx/pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025" \
        -maxdepth 1 -type f -name 'log_*.txt' -printf '%T@ %p\n' 2>/dev/null \
        | sort -n | tail -1 | cut -d' ' -f2-
}

verify_stack() {
    require_docker

    log "checking containers"
    docker inspect fs25-linux >/dev/null 2>&1 || die "fs25-linux container does not exist"
    state="$(docker inspect fs25-linux --format '{{.State.Status}}')"
    health="$(docker inspect fs25-linux --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}')"
    log "fs25-linux state=$state health=$health"
    [[ "$state" == "running" ]] || die "fs25-linux is not running"

    log "checking runtime script and Steam bridge"
    docker exec fs25-linux bash -lc "grep -n 'DLL_OVERRIDES' /usr/local/bin/scripts/run-server.sh; ! grep -n 'lsteamclient=n' /usr/local/bin/scripts/run-server.sh" >/tmp/fs25ctl-dll-check.txt
    cat /tmp/fs25ctl-dll-check.txt

    bridge="$(docker exec fs25-linux readlink -f /home/steam/.steam/sdk64/steamclient.so)"
    log "steam bridge=$bridge"
    [[ "$bridge" == "/data/steam-client/.steam/debian-installation/linux64/steamclient.so" ]] \
        || die "unexpected Steam bridge path"

    log "checking Steam login cache"
    docker exec fs25-linux grep -q "${STEAM_USERNAME:-}" /data/steam-client/.steam/debian-installation/config/loginusers.vdf \
        || die "Steam login cache missing expected account"
    log "Steam login cache contains expected account"

    log "checking FS25 processes"
    docker exec fs25-linux bash -lc "ps -ef | grep -E 'FarmingSimulator2025Game|dedicatedServer' | grep -v grep"

    log "checking UDP 10823 bind"
    docker exec fs25-linux bash -lc "cat /proc/net/udp /proc/net/udp6 /proc/net/tcp /proc/net/tcp6 | grep ':2A47'" \
        || die "port 10823 is not visible in container socket tables"

    log "checking latest game log"
    game_log="$(latest_game_log)"
    [[ -n "$game_log" && -f "$game_log" ]] || die "no FS25 game log found yet"
    tail -30 "$game_log"
    grep -q 'Started network game (10823)' "$game_log" || die "latest log does not show network game start"
    if grep -E 'Error 8|Unable to start game server process|master server|Error:' "$game_log"; then
        die "latest game log contains an error marker"
    fi

    log "checking Web UI"
    code="$(curl -fsS http://localhost:${FS25_WEB_PORT:-8076}/ -o /dev/null -w '%{http_code}' || true)"
    [[ "$code" == "200" || "$code" == "301" || "$code" == "302" ]] \
        || die "unexpected Web UI HTTP status: $code"
    log "Web UI HTTP status=$code"
}

cmd="${1:-}"
case "$cmd" in
    init)
        init_project
        ;;
    preseed)
        require_docker
        ./preseed.sh "${2:-}"
        ;;
    build)
        require_docker
        $COMPOSE build fs25-linux
        ;;
    up)
        require_docker
        init_project
        $COMPOSE up -d fs25-linux novnc
        ;;
    down)
        require_docker
        $COMPOSE down
        ;;
    restart)
        require_docker
        $COMPOSE up -d --force-recreate fs25-linux novnc
        ;;
    logs)
        require_docker
        $COMPOSE logs -f fs25-linux
        ;;
    shell)
        require_docker
        $COMPOSE exec fs25-linux bash
        ;;
    update)
        require_docker
        $COMPOSE run --rm fs25-linux steamcmd-download
        $COMPOSE up -d fs25-linux novnc
        ;;
    validate)
        require_docker
        STEAMCMD_VALIDATE=+validate $COMPOSE run --rm fs25-linux steamcmd-download
        $COMPOSE up -d fs25-linux novnc
        ;;
    verify)
        if [[ -f .env ]]; then
            set -a
            # shellcheck disable=SC1091
            . ./.env
            set +a
        fi
        [[ -n "${STEAM_USERNAME:-}" ]] || die "STEAM_USERNAME is not set in .env"
        verify_stack
        ;;
    backup)
        backup_data
        ;;
    ""|-h|--help|help)
        usage
        ;;
    *)
        usage
        die "unknown command: $cmd"
        ;;
esac
