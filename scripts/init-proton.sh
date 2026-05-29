#!/usr/bin/env bash
#
# Download GE-Proton to $PROTON_DIR if not already present, then wire up
# the Steam client libraries so SteamAPI_Init succeeds at server launch.
#
# Idempotent: safe to call on every container start.

set -euo pipefail

log()  { printf '\033[1;36m[init-proton]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[init-proton]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[init-proton]\033[0m %s\n' "$*" >&2; exit 1; }

: "${PROTON_DIR:?PROTON_DIR not set}"
: "${STEAM_CONFIG_DIR:?STEAM_CONFIG_DIR not set}"
: "${STEAM_COMPAT_DATA_PATH:?STEAM_COMPAT_DATA_PATH not set}"

GE_VERSION="GE-Proton10-34"
GE_URL="https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${GE_VERSION}/${GE_VERSION}.tar.gz"
GE_DIR="$PROTON_DIR/$GE_VERSION"
PROTON_BIN="$GE_DIR/proton"

# ── 1. Download GE-Proton if missing ─────────────────────────────────────────
if [[ -x "$PROTON_BIN" ]]; then
    log "$GE_VERSION already installed at $GE_DIR"
else
    log "downloading $GE_VERSION (~490 MB, one-time)"
    mkdir -p "$PROTON_DIR"

    TMP_TAR="$(mktemp -p /tmp "$GE_VERSION.XXXXXX.tar.gz")"
    trap 'rm -f "$TMP_TAR"' EXIT

    curl -L --progress-bar "$GE_URL" -o "$TMP_TAR"
    log "extracting to $PROTON_DIR ..."
    tar -xzf "$TMP_TAR" -C "$PROTON_DIR"

    [[ -x "$PROTON_BIN" ]] || die "extraction complete but $PROTON_BIN not found"
    log "$GE_VERSION ready"
fi

# ── 2. Keep GE-Proton's real Steam bridge DLL intact ─────────────────────────
# Public builds require a real Steam account that owns FS25. Do not install
# emulators or stub Steam libraries; Proton's builtin lsteamclient bridge needs
# the original legacycompat DLL plus a running Linux Steam client.
LEGACY_DIR="$GE_DIR/legacycompat"
LEGACY_DLL="$LEGACY_DIR/steamclient64.dll"

log "ensuring GE-Proton's original steamclient64.dll is used"
if [[ -f "$LEGACY_DLL.orig" ]]; then
    cp -f "$LEGACY_DLL.orig" "$LEGACY_DLL"
    log "restored original steamclient64.dll from backup"
elif [[ -f "$LEGACY_DLL" ]]; then
    log "legacycompat/steamclient64.dll present"
else
    warn "$LEGACY_DLL not found yet; Proton may populate it during first setup"
fi

# ── 3. Force Proton to re-copy Steam DLLs into the prefix ────────────────────
# Proton skips the copy when its config_info file matches the current state.
# Removing it causes Proton to re-run the prefix setup on the next launch,
# which picks up our newly created legacycompat/steamclient64.dll.
CONFIG_INFO="$STEAM_COMPAT_DATA_PATH/config_info"
if [[ -f "$CONFIG_INFO" ]]; then
    rm -f "$CONFIG_INFO"
    log "removed config_info — prefix will refresh on next launch"
fi
