# Architecture

## Process Model

The container starts:

1. Xvfb on display `:99`
2. x11vnc for interactive Steam login
3. Linux Steam GUI client
4. FS25 Dedicated Server Web UI, `dedicatedServer.exe`

The startup script launches only `dedicatedServer.exe`. The game server,
`FarmingSimulator2025Game.exe -server`, is spawned by the Web UI when an admin
loads a savegame from the Web UI panel.

A healthy running session has both processes:

```bash
docker exec fs25-linux ps -ef | grep -E 'dedicatedServer|FarmingSimulator2025Game' | grep -v grep
```

## Savegame Handling

On startup, `run-server.sh` copies each `savegameN/` directory from the host
volume (`/data/savegame`) into the Proton Wine prefix
(`~/.../My Games/FarmingSimulator2025/`). The game reads and writes saves in
the Wine prefix during its lifetime.

On clean shutdown (SIGTERM/SIGINT), the script syncs modified saves back to the
host volume. Back up regularly with `./fs25ctl.sh backup` — a hard kill
(SIGKILL, OOM) will bypass the sync.

## Proton and Steam Bridge

GE-Proton is downloaded into `proton/` and reused across image rebuilds.

FS25 runs with:

```text
WINEDLLOVERRIDES=lsteamclient=b
```

The Linux Steam client library is linked at:

```text
/home/steam/.steam/sdk64/steamclient.so
```

and points to:

```text
/data/steam-client/.steam/debian-installation/linux64/steamclient.so
```

This lets Proton's builtin `lsteamclient` bridge talk to the running Linux Steam
client.

## Volumes

| Host path | Container path | Purpose |
|---|---|---|
| `steamcmd-config/` | `/data/steamcmd-config` | SteamCMD session state |
| `steam-client/` | `/data/steam-client` | Steam GUI install and auth cache |
| `game/` | `/data/game` | Steam-downloaded FS25 files |
| `savegame/` | `/data/savegame` | server configs and saves |
| `mods/` | `/data/mods` | mod zip files |
| `proton/` | `/data/proton` | GE-Proton runtime |
| `proton_pfx/` | `/data/proton_pfx` | Proton compat prefix |
| `logs/` | `/data/logs` | local diagnostics |

## Web UI Forwarding

The FS25 Web UI binds inside Wine. The startup script runs TCP forwarders so the
host mappings can reach the Web UI on the compose ports.

## Public Build Boundary

The public build intentionally does not include Steam emulators, game binaries,
or DRM bypass tooling. Users must own FS25 on Steam and authenticate with Steam.
