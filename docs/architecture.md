# Architecture

This project runs the Steam version of Farming Simulator 25 Dedicated Server on
Linux by combining Docker, SteamCMD, the real Linux Steam client, Xvfb, x11vnc,
noVNC, and GE-Proton.

## Image And Runtime Dependencies

The Docker image is based on `steamcmd/steamcmd:debian-12`. The image installs
system/runtime dependencies only; it does not include FS25 game files.

Key image dependencies:

- SteamCMD and the Linux Steam client
- `tini`
- `xvfb`, `x11vnc`, `xauth`, `x11-utils`, `xdotool`
- `dbus-x11`
- `python3`
- Vulkan/Mesa runtime packages
- standard utilities such as `curl`, `rsync`, `unzip`, `zip`, `procps`, `psmisc`

The image does not install system Wine or winetricks. GE-Proton supplies the Wine
runtime used for FS25.

## Install, Build, And Runtime Phases

Image build:

1. Starts from `steamcmd/steamcmd:debian-12`.
2. Installs OS packages and the Linux Steam client.
3. Creates a `steam` user with uid/gid `1000`.
4. Creates empty `/data/*` mount points.
5. Copies `entrypoint.sh` and `scripts/`.

First runtime:

1. `init-proton.sh` downloads GE-Proton into `/data/proton` if missing.
2. `steamcmd-download.sh` downloads the Windows FS25 app into `/data/game` if
   the game executable is missing.
3. `run-server.sh` creates/refreshes the Proton prefix under `/data/proton_pfx`.
4. Steam GUI login may require noVNC/VNC interaction.

Ongoing runtime:

- Game files, Steam auth, saves, mods, Proton, and logs persist in bind-mounted
  host directories.
- Rebuilding the image does not delete runtime state.
- `./fs25ctl.sh update` runs SteamCMD and then starts the stack without forcing a
  full recreation; use `./fs25ctl.sh restart` for an explicit force-recreate.

## Entrypoint Modes

`entrypoint.sh` dispatches on the first argument:

| Mode | Purpose |
|---|---|
| `init` | Download/prepare Proton and exit |
| `steamcmd-download` | Download/update FS25 via SteamCMD and exit |
| `server` | Default: initialize Proton, download if needed, then run server |
| `shell` | Open an interactive container shell |

## Startup Lifecycle

`scripts/run-server.sh` is the main runtime script. It:

1. Links persistent Steam client directories into the `steam` user's home.
2. Selects the requested Proton version or the newest available version.
3. Locates the FS25 game executable under `/data/game`.
4. Creates the FS25 "My Games" directory inside the Proton prefix.
5. Links `mods/` into the FS25 profile.
6. Copies host `savegameN/` directories into the Wine profile as real
   directories, not symlinks.
7. Links dedicated-server XML config files into the locations FS25 checks.
8. Starts Xvfb on `:99`.
9. Starts x11vnc on port `5900`.
10. Starts a DBus session for Steam.
11. Truncates the persistent Steam login log to avoid stale readiness detection.
12. Starts the real Linux Steam GUI client.
13. Links Proton's Steam bridge to the real Linux Steam client library.
14. Waits up to 90 seconds for Steam login/session readiness.
15. Starts TCP forwarders for the FS25 web panel.
16. Launches `dedicatedServer.exe` via GE-Proton.
17. Waits on `dedicatedServer.exe`; on clean shutdown, syncs saves back to the
    host `savegame/` volume.

## Critical Process Constraint

Launch only `dedicatedServer.exe`.

`dedicatedServer.exe` is the manager process. It serves the web admin panel and
starts/stops `FarmingSimulator2025Game.exe -server` when an admin starts a
savegame from the panel. Launching `FarmingSimulator2025Game.exe` directly can
create an orphaned process that the manager later kills.

A healthy running session has both processes:

```bash
docker exec fs25-linux ps -ef | grep -E 'dedicatedServer|FarmingSimulator2025Game' | grep -v grep
```

## Steam Bridge

FS25 needs a real running Linux Steam client. The runtime creates this bridge:

```text
/home/steam/.steam/sdk64/steamclient.so
  -> /data/steam-client/.steam/debian-installation/linux64/steamclient.so
```

FS25 is launched with:

```text
WINEDLLOVERRIDES=lsteamclient=b
```

That makes Proton use its builtin `lsteamclient` bridge while talking to the
real Linux Steam client.

## Filesystem Layout

| Host path | Container path | Purpose |
|---|---|---|
| `steamcmd-config/` | `/data/steamcmd-config` | SteamCMD session state |
| `steam-client/` | `/data/steam-client` | Steam GUI install and auth cache |
| `game/` | `/data/game` | Steam-downloaded FS25 files |
| `savegame/` | `/data/savegame` | Server configs and saves |
| `mods/` | `/data/mods` | FS25 mod zip files |
| `proton/` | `/data/proton` | GE-Proton runtime |
| `proton_pfx/` | `/data/proton_pfx` | Proton compat prefix |
| `logs/` | `/data/logs` | Local diagnostics |
| `backups/` | `n/a` | Archives created by `./fs25ctl.sh backup` |

FS25 reads and writes its active profile under the Proton prefix:

```text
proton_pfx/pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025/
```

On clean shutdown, `run-server.sh` syncs `savegameN/` directories from the Wine
profile back to `savegame/`. A hard kill, OOM, or host crash can bypass that
sync, so use `./fs25ctl.sh backup` regularly.

## Web UI Forwarding And Ports

The FS25 web admin panel listens inside the Proton/Wine environment. The runtime
starts Python TCP forwarders:

```text
container 8080 -> Wine/local 8081
container 8443 -> Wine/local 8445
```

Compose publishes:

| Service | Host port | Container port |
|---|---:|---:|
| FS25 game traffic | `10823/tcp+udp` | `10823/tcp+udp` |
| Web UI HTTP | `8076/tcp` | `8080/tcp` |
| VNC | `5900/tcp` | `5900/tcp` |
| noVNC | `6080/tcp` | `6080/tcp` |

VNC and noVNC expose the Steam desktop. Limit them with a firewall, VPN, SSH
tunnel, or trusted-LAN-only routing.

The runtime still starts an internal TLS forwarder for the FS25 panel, but this
project does not publish that TLS port on the host by default. The intended
default is simple HTTP admin access on a trusted LAN.

## Host Assumptions

Verified assumptions:

- Linux host with Docker Engine and Compose v2.
- `amd64`/x86_64 architecture.
- A Steam account that owns Farming Simulator 25.
- Sufficient disk space for the game, Proton, prefix, saves, mods, and backups.

Needs confirmation on other hosts:

- Whether `privileged: true` is strictly required.
- Whether hard-coded group IDs `109` and `44` match the host render/video groups.
- Minimum CPU/RAM requirements beyond the local Compose defaults.
- Whether host-side TLS publishing is useful beyond a trusted LAN deployment.

## Public Build Boundary

The public build intentionally does not include Steam emulators, game binaries,
mods, savegames, Steam credentials, or DRM/ownership-bypass tooling. Users must
own FS25 on Steam and authenticate with Steam.
