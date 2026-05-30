#!/usr/bin/env bash
#
# Download GE-Proton and/or Valve Proton to $PROTON_DIR if not already present,
# then wire up the Steam client libraries so SteamAPI_Init succeeds at server launch.
#
# Idempotent: safe to call on every container start.
#
# Configurable via env vars:
#   PROTON_VERSION              — primary GE-Proton version (default: GE-Proton10-34)
#   SECOND_PROTON_VERSION       — secondary Proton version to download (default: empty = skip)
#   SECOND_PROTON_SOURCE        — "ge" for GE-Proton or "valve" for Valve Proton (default: ge)

set -euo pipefail

log()  { printf '\033[1;36m[init-proton]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[init-proton]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[init-proton]\033[0m %s\n' "$*" >&2; exit 1; }

: "${PROTON_DIR:?PROTON_DIR not set}"
: "${STEAM_CONFIG_DIR:?STEAM_CONFIG_DIR not set}"
: "${STEAM_COMPAT_DATA_PATH:?STEAM_COMPAT_DATA_PATH not set}"

# ── Primary GE-Proton ──────────────────────────────────────────────────────────
GE_VERSION="${PROTON_VERSION:-GE-Proton10-34}"
GE_URL="https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${GE_VERSION}/${GE_VERSION}.tar.gz"
GE_DIR="$PROTON_DIR/$GE_VERSION"
GE_BIN="$GE_DIR/proton"

download_proton() {
    local version="$1" url="$2" dir="$3" bin="$4"
    if [[ -x "$bin" ]]; then
        log "$version already installed at $dir"
        return 0
    fi
    log "downloading $version (~490 MB, one-time)"
    mkdir -p "$PROTON_DIR"
    local tmp_tar
    tmp_tar="$(mktemp -p /tmp "${version}.XXXXXX.tar.gz")"
    curl -L --progress-bar "$url" -o "$tmp_tar"
    log "extracting to $PROTON_DIR ..."
    tar -xzf "$tmp_tar" -C "$PROTON_DIR"
    rm -f "$tmp_tar"
    [[ -x "$bin" ]] || die "extraction complete but $bin not found"
    log "$version ready"
}

# ── 1. Download primary GE-Proton if missing ───────────────────────────────────
download_proton "$GE_VERSION" "$GE_URL" "$GE_DIR" "$GE_BIN"

# ── 2. Download secondary Proton if requested ──────────────────────────────────
# SECOND_PROTON_VERSION / SECOND_PROTON_SOURCE are passed from docker-compose.yml
# which maps them from FS25_SECOND_PROTON_VERSION / FS25_SECOND_PROTON_SOURCE in .env

if [[ -n "${SECOND_PROTON_VERSION:-}" ]]; then
    if [[ "${SECOND_PROTON_SOURCE:-ge}" == "valve" ]]; then
        SECOND_URL="https://github.com/ValveSoftware/Proton/releases/download/${SECOND_PROTON_VERSION}/${SECOND_PROTON_VERSION}.tar.gz"
        SECOND_DIR="$PROTON_DIR/$SECOND_PROTON_VERSION"
        SECOND_BIN="$SECOND_DIR/proton"
    else
        SECOND_URL="https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${SECOND_PROTON_VERSION}/${SECOND_PROTON_VERSION}.tar.gz"
        SECOND_DIR="$PROTON_DIR/$SECOND_PROTON_VERSION"
        SECOND_BIN="$SECOND_DIR/proton"
    fi
    download_proton "$SECOND_PROTON_VERSION" "$SECOND_URL" "$SECOND_DIR" "$SECOND_BIN" || true
fi

# ── 3. Keep GE-Proton's real Steam bridge DLL intact ───────────────────────────
# Public builds require a real Steam account that owns FS25. Do not install
# emulators or stub Steam libraries; Proton's builtin lsteamclient bridge needs
# the original legacycompat DLL plus a running Linux Steam client.
LEGACY_DIR="$GE_DIR/legacycompat"
LEGACY_DLL="$LEGACY_DIR/steamclient64.dll"

STEAM_CLIENT_DLL="/data/steam-client/.steam/debian-installation/steamclient64.dll"

log "ensuring GE-Proton's original steamclient64.dll is used"
if [[ -f "$LEGACY_DLL.orig" ]]; then
    cp -f "$LEGACY_DLL.orig" "$LEGACY_DLL"
    log "restored original steamclient64.dll from backup"
elif [[ -f "$LEGACY_DLL" ]]; then
    log "legacycompat/steamclient64.dll present"
elif [[ -f "$STEAM_CLIENT_DLL" ]]; then
    # GE-Proton does not ship legacycompat/ pre-populated; the Linux Steam client
    # owns the real steamclient64.dll. Create the directory and link it so Proton
    # copies it into the Wine prefix (C:\Program Files (x86)\Steam\) on init.
    mkdir -p "$LEGACY_DIR"
    ln -sf "$STEAM_CLIENT_DLL" "$LEGACY_DLL"
    log "linked steamclient64.dll from Steam client into $LEGACY_DIR/"
else
    warn "$STEAM_CLIENT_DLL not found; game child process may fail to load Steam bridge"
fi

# ── 4. Force Proton to re-copy Steam DLLs into the prefix ──────────────────────
# Proton skips the copy when its config_info file matches the current state.
# Removing it causes Proton to re-run the prefix setup on the next launch,
# which picks up our newly created legacycompat/steamclient64.dll.
CONFIG_INFO="$STEAM_COMPAT_DATA_PATH/config_info"
if [[ -f "$CONFIG_INFO" ]]; then
    rm -f "$CONFIG_INFO"
    log "removed config_info — prefix will refresh on next launch"
fi
