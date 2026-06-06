#!/usr/bin/env bash
#
# One-shot Steam pre-seed for the FS25 Linux stack.
#
# What it does (no choices for the operator to make):
#   1. Prompts for your Steam username.
#   2. Spins up the official steamcmd container with this project's
#      steamcmd-config/ bind-mounted at the right path.
#   3. Runs `steamcmd +login <user>` interactively. You type your
#      password and one Steam Guard code when prompted.
#   4. Copies the resulting config.vdf + ssfn<digits> sentry into
#      ./steamcmd-config/ (where the FS25 server container will read
#      them).
#   5. Writes .env so STEAM_USERNAME is set for `docker compose up`.
#
# After this runs successfully you can `docker compose up -d` and it
# logs into Steam non-interactively forever (until Steam invalidates
# the token, which is rare).
#
# Usage:
#   cd fs25-dedicated-proton
#   ./preseed.sh                  # prompts for username
#   ./preseed.sh your_username    # or pass it

set -euo pipefail

# Always run from the project dir so relative paths work no matter where
# the operator invoked the script.
cd "$(dirname "$(readlink -f "$0")")"

GREEN='\033[1;32m'; YELLOW='\033[1;33m'; RED='\033[1;31m'; NC='\033[0m'
say()  { printf "${GREEN}[preseed]${NC} %s\n" "$*"; }
warn() { printf "${YELLOW}[preseed]${NC} %s\n" "$*"; }
die()  { printf "${RED}[preseed]${NC} %s\n" "$*" >&2; exit 1; }

# --- preflight ---------------------------------------------------------
command -v docker >/dev/null || die "docker not found in PATH"
docker info >/dev/null 2>&1 || die "docker daemon unreachable (try sudo, or add yourself to the docker group)"

[[ -d steamcmd-config ]] || die "steamcmd-config/ dir not found — run ./fs25ctl.sh init first"

# --- get username ------------------------------------------------------
STEAM_USERNAME="${1:-}"
if [[ -z "$STEAM_USERNAME" ]]; then
    read -r -p "Steam username: " STEAM_USERNAME
fi
[[ -n "$STEAM_USERNAME" ]] || die "no username given"

# --- interactive steamcmd login ---------------------------------------
say "starting steamcmd for the configured Steam account"
say "you will be prompted for your Steam password and one Steam Guard code"
say "(the password is NOT stored anywhere; only the sentry file is kept)"
echo

# Mount our steamcmd-config dir AT THE PATH steamcmd uses for its data
# (/root/.local/share/Steam — the XDG location the official image uses).
# This means steamcmd writes its sentry, config.vdf and everything else
# directly onto the host bind mount in one shot. Then we chown the files
# to uid 1000 so the runtime container (which runs as the steam user) can
# read them.
docker run --rm -it \
    -e STEAM_USERNAME="$STEAM_USERNAME" \
    -v "$(pwd)/steamcmd-config:/root/.local/share/Steam" \
    --entrypoint bash \
    steamcmd/steamcmd:debian-12 -c '
        set -e
        steamcmd +login "$STEAM_USERNAME" +quit
        chown -R 1000:1000 /root/.local/share/Steam
        chmod 600 /root/.local/share/Steam/config/config.vdf 2>/dev/null || true
        chmod 600 /root/.local/share/Steam/ssfn* 2>/dev/null || true
        ls -la /root/.local/share/Steam/config/config.vdf
        ls -la /root/.local/share/Steam/ssfn* 2>/dev/null || echo '(no ssfn file — common with mobile-app Guard; sentry still persisted)'
    '

# --- sanity-check the artifacts landed --------------------------------
if [[ ! -s steamcmd-config/config/config.vdf ]]; then
    die "preseed failed: steamcmd-config/config/config.vdf missing or empty"
fi

# --- write .env -------------------------------------------------------
if [[ -f .env ]]; then
    # Preserve any other vars; replace STEAM_USERNAME line in-place.
    if grep -q '^STEAM_USERNAME=' .env ; then
        tmp_env="$(mktemp)"
        awk -v user="$STEAM_USERNAME" 'BEGIN{done=0} /^STEAM_USERNAME=/ && !done {print "STEAM_USERNAME=" user; done=1; next} {print}' .env > "$tmp_env"
        mv "$tmp_env" .env
    else
        printf "STEAM_USERNAME=%s\n" "$STEAM_USERNAME" >> .env
    fi
else
    cat > .env <<EOF
STEAM_USERNAME=$STEAM_USERNAME
STEAMCMD_VALIDATE=
TZ=America/New_York
FS25_GAME_PORT=10823
FS25_WEB_PORT=8076
FS25_VNC_PORT=5900
FS25_NOVNC_PORT=6080
EOF
fi

echo
say "preseed complete"
say "  SteamCMD session files were written to steamcmd-config/"
say "  STEAM_USERNAME was written to .env"
echo
say "next: docker compose up -d  (then: docker compose logs -f fs25-linux)"
