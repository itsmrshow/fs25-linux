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

# Pick the requested Proton version (FS25_PROTON_VERSION), falling back to newest.
PROTON_VERSION="${FS25_PROTON_VERSION:-}"
if [[ -n "$PROTON_VERSION" ]]; then
    GE_INSTALL_PATH="$PROTON_DIR/$PROTON_VERSION"
    if [[ ! -x "$GE_INSTALL_PATH/proton" ]]; then
        die "requested Proton version $PROTON_VERSION not found at $GE_INSTALL_PATH/proton"
    fi
else
    GE_INSTALL_PATH="$(ls -dt "$PROTON_DIR"/GE-Proton* "$PROTON_DIR"/proton-* 2>/dev/null | head -1)"
    [[ -n "$GE_INSTALL_PATH" && -x "$GE_INSTALL_PATH/proton" ]] \
        || die "no Proton found in $PROTON_DIR — run: docker compose run --rm fs25-linux init"
fi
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

# Savegame dirs — use real directories, not symlinks.
# FS25's save flow is: backup old save → write to tempsavegame → rename(tempsavegame, savegame1).
# If savegame1 is a symlink, that final rename fails with ENOTDIR on Linux.
# Priority: keep existing Wine-prefix data (live session) over host-volume seed.
sync_saves_to_host() {
    log "syncing saves to host volume"
    shopt -s nullglob
    for wine_save in "$MY_GAMES_DIR"/savegame[0-9]* ; do
        [[ -d "$wine_save" && ! -L "$wine_save" ]] || continue
        name="$(basename "$wine_save")"
        [[ "$name" =~ ^savegame[0-9]+$ ]] || continue
        [[ -n "$(ls -A "$wine_save" 2>/dev/null)" ]] || continue
        host_save="$FS25_SAVEGAME_DIR/$name"
        rm -rf "$host_save"
        mkdir -p "$host_save"
        cp -a "$wine_save/." "$host_save/" 2>/dev/null || true
        log "synced $name to host volume"
    done
    shopt -u nullglob
}

shopt -s nullglob
for sgdir in "$FS25_SAVEGAME_DIR"/savegame[0-9]* ; do
    name="$(basename "$sgdir")"
    [[ "$name" =~ ^savegame[0-9]+$ ]] || continue   # skip savegame1_pre-restore-* etc
    wine_save="$MY_GAMES_DIR/$name"
    if [[ -d "$wine_save" && ! -L "$wine_save" && -n "$(ls -A "$wine_save" 2>/dev/null)" ]]; then
        log "savegame $name: retaining existing Wine-prefix data"
    else
        rm -rf "$wine_save"
        mkdir -p "$wine_save"
        if [[ -n "$(ls -A "$sgdir" 2>/dev/null)" ]]; then
            cp -a "$sgdir/." "$wine_save/"
            log "savegame $name: seeded from host volume ($(ls "$wine_save" | wc -l) files)"
        else
            log "savegame $name: created empty dir in Wine prefix"
        fi
    fi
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

shutdown_handler() {
    log "shutting down"
    kill "${WEBUI_PID:-0}" "${GAME_PID:-0}" "${FORWARD_HTTP_PID:-0}" "${FORWARD_HTTPS_PID:-0}" "${STEAM_PID:-0}" "${VNC_PID:-0}" 2>/dev/null || true
    kill "$XVFB_PID" 2>/dev/null || true
    sync_saves_to_host
}
trap shutdown_handler INT TERM EXIT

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

# Truncate the Steam UI login log before launching Steam. It is persistent and
# otherwise retains the PREVIOUS boot's "SetLoginState: Success" line, which made
# the readiness gate below pass in ~1s — launching the game server before Steam
# finished authenticating, so Steam denied appID 2300320 and the server crashed.
STEAM_LOGIN_LOG="/data/steam-client/.steam/debian-installation/logs/steamui_login.txt"
: > "$STEAM_LOGIN_LOG" 2>/dev/null || true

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
log "Steam account configured (redacted)."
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

# ── Ensure steamclient64.dll is present in the Wine prefix ────────────────────
# FarmingSimulator2025Game.exe (spawned by the manager) loads this DLL from
# C:\Program Files (x86)\Steam\ inside the Wine prefix. GE-Proton normally
# copies it from its legacycompat/ dir during prefix init, but that dir is
# not pre-populated — we symlink it directly as a reliable fallback.
WINE_STEAM_DIR="$STEAM_COMPAT_DATA_PATH/pfx/drive_c/Program Files (x86)/Steam"
WINE_STEAM_DLL="$WINE_STEAM_DIR/steamclient64.dll"
STEAM_CLIENT_DLL="/data/steam-client/.steam/debian-installation/steamclient64.dll"
if [[ -f "$WINE_STEAM_DLL" ]]; then
    log "steamclient64.dll already present in Wine prefix"
elif [[ -f "$STEAM_CLIENT_DLL" ]]; then
    mkdir -p "$WINE_STEAM_DIR"
    ln -sf "$STEAM_CLIENT_DLL" "$WINE_STEAM_DLL"
    log "linked steamclient64.dll into Wine prefix C:\\Program Files (x86)\\Steam\\"
else
    warn "steamclient64.dll missing — game child process may fail to load Steam bridge"
fi

# Start TCP forwarders to allow access to Web panel from outside the container
log "starting TCP port forwarders"
python3 /usr/local/bin/scripts/tcp-forward.py 8080 8081 >/dev/null 2>&1 &
FORWARD_HTTP_PID=$!
python3 /usr/local/bin/scripts/tcp-forward.py 8443 8445 >/dev/null 2>&1 &
FORWARD_HTTPS_PID=$!

# dedicatedServer.exe is the manager: it serves the web panel AND spawns/stops the
# game server (FarmingSimulator2025Game.exe) itself when an admin starts a savegame
# from the panel. We must NOT launch the game server ourselves — doing so leaves an
# orphan the manager kills on admin login, after which its own spawn fails. We launch
# only the manager, with the full Steam environment so the game server it spawns
# inherits working Steam auth (appID 2300320). It runs in this same prefix.
WEBUI_EXE_PATH="$STEAM_INSTALL_DIR/dedicatedServer.exe"

log "launching FS25 Dedicated Server manager (web panel + game server) via GE-Proton"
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
WINEFSYNC=0 \
WINEESYNC=0 \
"$PROTON_BIN" run "$(basename "$WEBUI_EXE_PATH")" &
WEBUI_PID=$!

# Wait on the manager process to keep the container running.
wait "$WEBUI_PID"
EXIT_CODE=$?
log "Dedicated Server manager exited with code $EXIT_CODE"
exit "$EXIT_CODE"
