#!/usr/bin/env bash
#
# Launch FS25 dedicated server via GE-Proton.
# Symlinks /data/savegame and /data/mods into the Proton prefix My Games
# path before handing off to `proton run`.
#
# On first run Proton initializes its compat prefix automatically (~1-2 min).
# Subsequent starts skip that and go straight to the server.

set -euo pipefail

log()  { printf '\033[1;36m[run-server]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[run-server]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[run-server]\033[0m %s\n' "$*" >&2; exit 1; }

: "${STEAM_COMPAT_DATA_PATH:?STEAM_COMPAT_DATA_PATH not set}"
: "${PROTON_DIR:?PROTON_DIR not set}"
: "${DISPLAY:?DISPLAY not set}"
: "${STEAM_INSTALL_DIR:?STEAM_INSTALL_DIR not set}"
: "${FS25_SAVEGAME_DIR:?FS25_SAVEGAME_DIR not set}"
: "${FS25_MODS_DIR:?FS25_MODS_DIR not set}"
: "${STEAM_USERNAME:?STEAM_USERNAME not set}"

if [[ "${STEAM_USE_REAL_CLIENT:-1}" != "1" ]]; then
    die "this public build supports only real Steam client mode; set STEAM_USE_REAL_CLIENT=1 or remove the variable"
fi

# Setup persistent Steam client directories.
log "setting up persistent Steam client directories"
PERSISTENT_STEAM="/data/steam-client"
mkdir -p "$PERSISTENT_STEAM/.steam" "$PERSISTENT_STEAM/Steam"

if [[ ! -L "$HOME/.steam" ]]; then
    rm -rf "$HOME/.steam"
    ln -sf "$PERSISTENT_STEAM/.steam" "$HOME/.steam"
    log "Linked $HOME/.steam -> $PERSISTENT_STEAM/.steam"
fi

mkdir -p "$HOME/.local/share"
if [[ ! -L "$HOME/.local/share/Steam" ]]; then
    rm -rf "$HOME/.local/share/Steam"
    ln -sf "$PERSISTENT_STEAM/Steam" "$HOME/.local/share/Steam"
    log "Linked $HOME/.local/share/Steam -> $PERSISTENT_STEAM/Steam"
fi

# Pick newest GE-Proton version present on the volume.
GE_INSTALL_PATH="$(ls -dt "$PROTON_DIR"/GE-Proton* 2>/dev/null | head -1)"
[[ -n "$GE_INSTALL_PATH" && -x "$GE_INSTALL_PATH/proton" ]] \
    || die "no GE-Proton found in $PROTON_DIR — run: docker compose run --rm fs25-linux init"
PROTON_BIN="$GE_INSTALL_PATH/proton"
log "proton: $GE_INSTALL_PATH"

SERVER_EXE_PATH="$(find "$STEAM_INSTALL_DIR" -maxdepth 3 -type f \
                       -iname 'FarmingSimulator2025Game.exe' | head -n1)"
[[ -n "$SERVER_EXE_PATH" ]] \
    || die "FarmingSimulator2025Game.exe not found under $STEAM_INSTALL_DIR"
log "server exe: $SERVER_EXE_PATH"

# Proton prefix is at $STEAM_COMPAT_DATA_PATH/pfx/
# FS25 reads its config and saves from the Windows My Games path.
WINE_USER="steamuser"
MY_GAMES_DIR="$STEAM_COMPAT_DATA_PATH/pfx/drive_c/users/$WINE_USER/Documents/My Games/FarmingSimulator2025"
mkdir -p "$MY_GAMES_DIR/dedicated_server"

# Mods
rm -rf "$MY_GAMES_DIR/mods"
ln -s "$FS25_MODS_DIR" "$MY_GAMES_DIR/mods"

# Savegame dirs
shopt -s nullglob
for sgdir in "$FS25_SAVEGAME_DIR"/savegame[0-9]* ; do
    name="$(basename "$sgdir")"
    rm -rf "$MY_GAMES_DIR/$name"
    ln -s "$sgdir" "$MY_GAMES_DIR/$name"
    log "linked savegame: $name"
done

# Dedicated-server config XMLs
for cfg in dedicatedServer.xml dedicatedServerConfig.xml modsSettings.xml ; do
    src="$FS25_SAVEGAME_DIR/$cfg"
    if [[ -f "$src" ]]; then
        # Link in root My Games folder
        rm -f "$MY_GAMES_DIR/$cfg"
        ln -s "$src" "$MY_GAMES_DIR/$cfg"
        # Link in dedicated_server subfolder
        rm -f "$MY_GAMES_DIR/dedicated_server/$cfg"
        ln -s "$src" "$MY_GAMES_DIR/dedicated_server/$cfg"
        # Link in game install dir for dedicatedServer.xml specifically
        if [[ "$cfg" == "dedicatedServer.xml" ]]; then
            rm -f "$STEAM_INSTALL_DIR/$cfg"
            ln -s "$src" "$STEAM_INSTALL_DIR/$cfg"
            log "linked $cfg to root, dedicated_server/, and game install dir"
        else
            log "linked $cfg to root and dedicated_server/"
        fi
    else
        warn "missing $src — server will use in-install defaults"
    fi
done
shopt -u nullglob

# Clean stale X locks (/tmp/.X11-unix is pre-created in the image as root).
rm -f /tmp/.X*-lock /tmp/.X11-unix/X* 2>/dev/null || true
log "starting Xvfb on $DISPLAY"
Xvfb "$DISPLAY" -screen 0 1280x720x24 -nolisten tcp &
XVFB_PID=$!

trap 'log "shutting down"; kill "${WEBUI_PID:-0}" "${GAME_PID:-0}" "${FORWARD_HTTP_PID:-0}" "${FORWARD_HTTPS_PID:-0}" "${STEAM_PID:-0}" "${VNC_PID:-0}" 2>/dev/null || true; \
      kill "$XVFB_PID" 2>/dev/null || true' INT TERM EXIT

for i in {1..30}; do
    xdpyinfo -display "$DISPLAY" >/dev/null 2>&1 && break
    sleep 0.5
    [[ $i -eq 30 ]] && die "Xvfb did not come up on $DISPLAY"
done
log "Xvfb ready"

# Start VNC server so user can connect to display :99 to log in to Steam GUI
log "starting x11vnc on port 5900"
x11vnc -display "$DISPLAY" -forever -shared -nopw -rfbport 5900 >/dev/null 2>&1 &
VNC_PID=$!

# Start DBus session bus for Steam.
if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    eval "$(dbus-launch --sh-syntax)"
    export DBUS_SESSION_BUS_ADDRESS
    log "started DBus session bus at $DBUS_SESSION_BUS_ADDRESS"
fi

log "starting Steam GUI client in the background"
STEAM_LAUNCHER="/data/steam-client/.steam/debian-installation/steam.sh"
if [[ -x "$STEAM_LAUNCHER" ]]; then
    "$STEAM_LAUNCHER" -no-cef-sandbox -silent &
else
    warn "$STEAM_LAUNCHER not found — falling back to distro steam launcher"
    steam -no-cef-sandbox -silent &
fi
STEAM_PID=$!

log "--------------------------------------------------------------------------------"
log "STEAM CLIENT LAUNCHED IN THE BACKGROUND."
log "On first boot, connect via noVNC/VNC and complete the Steam login if prompted."
log "Account: $STEAM_USERNAME"
log "--------------------------------------------------------------------------------"

log "linking Proton to the real Steam client library"
STEAM_CLIENT_SO="/data/steam-client/.steam/debian-installation/linux64/steamclient.so"
[[ -f "$STEAM_CLIENT_SO" ]] \
    || die "real Steam client library missing at $STEAM_CLIENT_SO"

rm -rf "$HOME/.steam/sdk64"
mkdir -p "$HOME/.steam/sdk64"
ln -sf "$STEAM_CLIENT_SO" "$HOME/.steam/sdk64/steamclient.so"
log "linked ~/.steam/sdk64/steamclient.so -> $STEAM_CLIENT_SO"

DLL_OVERRIDES="lsteamclient=b"

log "Steam/Proton preflight:"
log "  WINEDLLOVERRIDES=$DLL_OVERRIDES"
SDK64_CLIENT="$HOME/.steam/sdk64/steamclient.so"
if [[ -e "$SDK64_CLIENT" ]]; then
    log "  sdk64 steamclient.so -> $(readlink -f "$SDK64_CLIENT")"
else
    warn "  sdk64 steamclient.so missing at $SDK64_CLIENT"
fi
LOGINUSERS_VDF="/data/steam-client/.steam/debian-installation/config/loginusers.vdf"
if [[ -f "$LOGINUSERS_VDF" ]]; then
    log "  loginusers.vdf present"
else
    warn "  loginusers.vdf missing at $LOGINUSERS_VDF"
fi
SERVER_EXE_DIR="$(dirname "$SERVER_EXE_PATH")"
STEAM_API_DLL="$SERVER_EXE_DIR/steam_api64.dll"
STEAM_API_ORIG="$SERVER_EXE_DIR/steam_api64.dll.orig"
if [[ -f "$STEAM_API_DLL" ]]; then
    if [[ -f "$STEAM_API_ORIG" ]]; then
        if cmp -s "$STEAM_API_DLL" "$STEAM_API_ORIG"; then
            log "  steam_api64.dll matches steam_api64.dll.orig"
        else
            warn "  steam_api64.dll differs from steam_api64.dll.orig"
        fi
    else
        log "  steam_api64.dll present"
    fi
else
    warn "  steam_api64.dll missing under $SERVER_EXE_DIR"
fi

STEAM_LOGIN_LOG="/data/steam-client/.steam/debian-installation/logs/steamui_login.txt"
log "waiting up to 90 seconds for Steam login/session readiness"
for i in {1..90}; do
    if [[ -f "$LOGINUSERS_VDF" ]] \
        && grep -q "${STEAM_USERNAME:-}" "$LOGINUSERS_VDF" \
        && [[ -f "$STEAM_LOGIN_LOG" ]] \
        && grep -q "SetLoginState: Success" "$STEAM_LOGIN_LOG" \
        && pgrep -f "/data/steam-client/.steam/debian-installation/ubuntu12_32/steam" >/dev/null; then
        log "Steam login/session readiness detected"
        break
    fi

    if pgrep -f "zenity --question --title=Steam installer" >/dev/null; then
        warn "Steam installer prompt detected; persisted Steam launcher did not start cleanly"
        break
    fi

    sleep 1
    [[ $i -eq 90 ]] && warn "Steam login/session readiness was not confirmed; continuing anyway"
done

# Start TCP forwarders to allow access to Web panel from outside the container
log "starting TCP port forwarders"
python3 /usr/local/bin/scripts/tcp-forward.py 8080 8081 >/dev/null 2>&1 &
FORWARD_HTTP_PID=$!
python3 /usr/local/bin/scripts/tcp-forward.py 8443 8445 >/dev/null 2>&1 &
FORWARD_HTTPS_PID=$!

# Define dedicatedServer.exe path
WEBUI_EXE_PATH="$STEAM_INSTALL_DIR/dedicatedServer.exe"

log "launching FS25 Dedicated Server Web UI via GE-Proton"
cd "$STEAM_INSTALL_DIR"
STEAM_COMPAT_DATA_PATH="$STEAM_COMPAT_DATA_PATH" \
STEAM_COMPAT_CLIENT_INSTALL_PATH="$GE_INSTALL_PATH" \
STEAM_COMPAT_INSTALL_PATH="$STEAM_INSTALL_DIR" \
PROTON_NO_SANDBOX=1 \
PROTON_USE_WINED3D=1 \
WINEDLLOVERRIDES="$DLL_OVERRIDES" \
SteamAppId=2300320 \
SteamGameId=2300320 \
UMU_ID=0 \
"$PROTON_BIN" run "$(basename "$WEBUI_EXE_PATH")" &
WEBUI_PID=$!

log "waiting 5 seconds for Web UI to initialize..."
sleep 5

cd "$(dirname "$SERVER_EXE_PATH")"
log "launching FS25 game server via GE-Proton"
log "FS25 log -> $MY_GAMES_DIR/log.txt"

STEAM_COMPAT_DATA_PATH="$STEAM_COMPAT_DATA_PATH" \
STEAM_COMPAT_CLIENT_INSTALL_PATH="$GE_INSTALL_PATH" \
STEAM_COMPAT_INSTALL_PATH="$(dirname "$SERVER_EXE_PATH")" \
PROTON_NO_SANDBOX=1 \
PROTON_USE_WINED3D=1 \
WINEDLLOVERRIDES="$DLL_OVERRIDES" \
SteamAppId=2300320 \
SteamGameId=2300320 \
UMU_ID=0 \
"$PROTON_BIN" run "$(basename "$SERVER_EXE_PATH")" -server &
GAME_PID=$!

# Wait on Web UI process to keep container running
wait "$WEBUI_PID"
EXIT_CODE=$?
log "Web UI exited with code $EXIT_CODE"
exit "$EXIT_CODE"
