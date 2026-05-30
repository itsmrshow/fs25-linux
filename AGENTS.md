# Agent Guide: FS25 Dedicated Server (Linux / GE-Proton / Docker)

## Project Type

Docker-based FS25 dedicated server running on Linux using GE-Proton, SteamCMD, the real Linux Steam client, Xvfb, and noVNC.

## Essential Commands

```bash
# First-time setup
./fs25ctl.sh init        # create local dirs + .env from .env.example
./preseed.sh             # one-time SteamCMD login/token setup (interactive)
./fs25ctl.sh build       # build docker image
./fs25ctl.sh up          # start fs25-linux + noVNC
./fs25ctl.sh verify      # health check (processes, ports, Steam bridge, game log)
./fs25ctl.sh logs        # follow container logs

# Ongoing operations
./fs25ctl.sh update      # SteamCMD update + recreate stack
./fs25ctl.sh validate    # SteamCMD update with +validate (full hash check)
./fs25ctl.sh restart     # recreate running stack
./fs25ctl.sh down        # stop stack
./fs25ctl.sh backup      # archive savegame/ + mods/ → backups/
./fs25ctl.sh shell       # interactive bash in the running container

# Direct docker compose
docker compose build fs25-linux
docker compose up -d fs25-linux novnc
docker compose logs -f fs25-linux
```

## Architecture

### Container Startup Sequence (in order)

1. **Xvfb** on display `:99` — headless X server required by Wine/Proton GUI components
2. **x11vnc** on port 5900 — VNC access to display `:99` for interactive Steam login
3. **Steam GUI client** — runs in background; persists login via `steam-client/` volume
4. **tcp-forward.py** (Python TCP forwarders) — forwards `localhost:8076→8080` and `localhost:8443→8445` so host ports reach Wine's web panel
5. **dedicatedServer.exe** — the **web panel manager**; also spawns the game server
6. **FarmingSimulator2025Game.exe -server** — spawned by the manager when an admin starts a savegame from the panel

### Critical Process Constraint

**Only launch `dedicatedServer.exe` — never `FarmingSimulator2025Game.exe` directly.**

`dedicatedServer.exe` is the manager that serves the web panel AND spawns `FarmingSimulator2025Game.exe -server` when an admin starts a savegame from the web UI. Launching the game exe directly creates an orphan that the manager kills on admin login, after which its own spawn fails.

### Web UI Ports

The FS25 web panel binds inside Wine on ports 8080 (HTTP) and 8445 (TLS). The compose file maps host `8076→8080` and `8443→8445`. The `tcp-forward.py` forwarders bridge these.

- Web UI: `http://<host>:8076`
- noVNC: `http://<host>:6080` (for first-boot Steam login)
- Game traffic: `10823/udp+tcp`

## Steam Bridge

FS25 requires a real running Linux Steam client. The bridge is:

```
~/.steam/sdk64/steamclient.so
  → /data/steam-client/.steam/debian-installation/linux64/steamclient.so
```

Set via:
```bash
WINEDLLOVERRIDES=lsteamclient=b
```

The `lsteamclient=b` override forces Proton to use its builtin `lsteamclient` bridge, which talks to the real Linux Steam client via the symlinked `steamclient.so`.

## Volume Layout

| Host path | Container path | Purpose |
|---|---|---|
| `game/` | `/data/game` | Steam-downloaded FS25 files |
| `savegame/` | `/data/savegame` | dedicatedServer.xml + savegame{N}/ dirs |
| `mods/` | `/data/mods` | FS25_*.zip mod files |
| `proton/` | `/data/proton` | GE-Proton runtime (~490 MB, persists across rebuilds) |
| `proton_pfx/` | `/data/proton_pfx` | Proton compat prefix (initialized on first launch) |
| `steam-client/` | `/data/steam-client` | Steam GUI install and login cache |
| `steamcmd-config/` | `/data/steamcmd-config` | SteamCMD auth/session files |
| `logs/` | `/data/logs` | Diagnostics |

All volume paths are gitignored. `game/`, `proton/`, `proton_pfx/`, and `steam-client/` survive `./fs25ctl.sh build`.

## Key File Roles

| File | Role |
|---|---|
| `entrypoint.sh` | Container dispatcher: `init`, `steamcmd-download`, `server` (default), `shell` |
| `scripts/init-proton.sh` | Downloads GE-Proton, restores steamclient64.dll, forces prefix refresh |
| `scripts/run-server.sh` | Sets up display, Steam symlinks, VNC, mod/savegame links, launches dedicatedServer.exe |
| `scripts/steamcmd-download.sh` | Runs SteamCMD to download/update FS25 |
| `scripts/tcp-forward.py` | Python TCP forwarders for web panel port mapping |
| `preseed.sh` | One-time SteamCMD credential/token setup |
| `fs25ctl.sh` | Operator wrapper: init, build, up, down, restart, logs, update, validate, verify, backup |

## Startup Flow in `run-server.sh`

1. Create persistent Steam client symlinks (`~/.steam`, `~/.local/share/Steam`)
2. Find exe path via `find` in `$STEAM_INSTALL_DIR`
3. Set up My Games directory (`pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025`)
4. Symlink `mods/` → `.../My Games/FarmingSimulator2025/mods`
5. Symlink each `savegame{N}/` dir into My Games folder
6. Symlink `dedicatedServer.xml`, `dedicatedServerConfig.xml`, `modsSettings.xml` into three locations (root My Games, `dedicated_server/`, game install dir)
7. Start Xvfb → wait for display → start x11vnc
8. Truncate Steam login log (prevents false-positive readiness detection)
9. Start Steam GUI client in background
10. Link `~/.steam/sdk64/steamclient.so` → real Linux steamclient.so
11. Wait up to 90s for Steam login readiness (`SetLoginState: Success` in steamui_login.txt)
12. Start TCP forwarders
13. Launch `dedicatedServer.exe` via `proton run`
14. `wait $WEBUI_PID` — container stays alive as long as the manager runs

## Configuration File Locations

FS25 reads config from Wine's "My Games" path inside the Proton prefix:

```
proton_pfx/pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025/
├── dedicatedServer.xml           (symlink → savegame/dedicatedServer.xml)
├── dedicatedServerConfig.xml      (symlink → savegame/dedicatedServerConfig.xml)
├── modsSettings.xml              (symlink → savegame/modsSettings.xml)
├── dedicated_server/
│   ├── dedicatedServer.xml
│   ├── dedicatedServerConfig.xml
│   ├── modsSettings.xml
│   └── logs/
└── mods/                         (symlink → mods/)
```

Game logs land in the same My Games directory.

## Steam Auth

- **First boot**: Steam may require interactive login. Connect via noVNC (`http://<server-ip>:6080`), log in, then restart.
- **SteamCMD auth**: Pre-seeded via `preseed.sh` using `config.vdf` + `ssfn<digits>` files in `steamcmd-config/`. Enables non-interactive steamcmd logins.
- **Token expiry**: If SteamCMD login fails with auth errors, re-run `./fs25ctl.sh preseed`.

## Proton Version Selection

- `FS25_PROTON_VERSION` in `.env` selects a specific version (e.g., `GE-Proton10-34`).
- If empty, `run-server.sh` auto-selects the newest version in `$PROTON_DIR/`.
- `init-proton.sh` downloads GE-Proton from GitHub releases and can also fetch a secondary Proton for comparison testing.

## Proton Prefix Refresh

The `config_info` file in `proton_pfx/` controls whether Proton re-runs prefix setup. Deleting it forces a full prefix re-initialization on next launch (takes ~1-2 min). `init-proton.sh` removes it automatically after restoring the legacy Steam DLL.

## Environment Variables

| Variable | Default | Purpose |
|---|---|---|
| `STEAM_USERNAME` | (required) | Steam account name |
| `STEAMCMD_VALIDATE` | empty | Set to `+validate` for full hash check |
| `FS25_PROTON_VERSION` | empty (auto) | Specific GE-Proton version |
| `FS25_SECOND_PROTON_VERSION` | empty | Secondary Proton version for testing |
| `FS25_SECOND_PROTON_SOURCE` | `ge` | `ge` or `valve` |
| `TZ` | `America/New_York` | Container timezone |
| `WINEDEBUG` | `err+all,warn+loaddll,warn+module` | Wine debug logging |
| `DISPLAY` | `:99` | X11 display (set in Dockerfile) |

## Gotchas and Non-Obvious Patterns

1. **Game exe only via manager**: `dedicatedServer.exe` is the only exe to launch. The game server is spawned by the manager itself.

2. **Steam login log truncation**: `run-server.sh` truncates `steamui_login.txt` at startup. Without this, the readiness gate (looking for `SetLoginState: Success`) can pass in ~1s on subsequent boots using stale log content, causing the game to launch before Steam finishes authenticating — leading to Error 8 / master server auth failure.

3. **Stale X locks**: `run-server.sh` cleans `/tmp/.X*-lock` before starting Xvfb. Without this, a stale lock from a previous crash causes Xvfb to fail silently.

4. **Proton prefix symlinks must be re-created each launch**: `run-server.sh` recreates mod/savegame/config symlinks on every container start. Do not assume they persist between restarts.

5. **`steam_api64.dll.orig` backup**: `steamcmd-download.sh` restores `steam_api64.dll.orig` → `steam_api64.dll` after every update to prevent Steamworks API corruption. The same pattern applies to `steamclient64.dll` in GE-Proton's `legacycompat/`.

6. **Proton waits 90s for Steam login readiness**: The readiness gate looks for `SetLoginState: Success` in `steamui_login.txt` and an active steam UI process. If Steam takes longer (e.g., on slow auth), the script warns but continues anyway.

7. **`config_info` deletion forces prefix refresh**: Used intentionally to make Proton re-copy the restored `steamclient64.dll` into the prefix on next launch.

8. **`WINEDLLOVERRIDES=lsteamclient=b` only**: Setting `lsteamclient=n` (blocking) breaks Steam auth. Only `b` (builtin) works with the real Steam client bridge.

9. **No `--force-recreate` after `update`**: The `update` command uses plain `docker compose up -d` (no `--force-recreate`) so it only recreates containers whose image changed. Use `restart` explicitly for full recreation.

10. **`steamcmd +force_install_dir` ordering**: Must come BEFORE `+login` in the steamcmd command line — a known steamcmd quirk.

## Verification Checklist

Run `./fs25ctl.sh verify` or manually check:

- Container state: running, health = healthy
- Steam bridge: `readlink -f ~/.steam/sdk64/steamclient.so` → `/data/steam-client/.steam/debian-installation/linux64/steamclient.so`
- Steam login cache: `loginusers.vdf` contains `$STEAM_USERNAME`
- Processes: both `dedicatedServer.exe` and `FarmingSimulator2025Game.exe -server` present
- UDP port 10823 bound in container
- Latest game log contains `Started network game (10823)`
- Web UI returns HTTP 200/301/302 at `http://localhost:8076/`

## Reset Procedures

**Reset Proton prefix** (if corrupted):
```bash
./fs25ctl.sh down
mv proton_pfx "proton_pfx.bak.$(date +%Y%m%d-%H%M%S)"
./fs25ctl.sh up
```

**Reset Steam auth** (if token expired):
```bash
./fs25ctl.sh down
./fs25ctl.sh preseed
./fs25ctl.sh up
```

**Full game re-download**:
```bash
./fs25ctl.sh down
rm -rf game
./fs25ctl.sh update   # or: docker compose run --rm fs25-linux steamcmd-download
```