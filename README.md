# FS25 Dedicated Server on Linux with Docker and GE-Proton

![Platform](https://img.shields.io/badge/platform-Linux-2f855a)
![Docker](https://img.shields.io/badge/runtime-Docker-2496ed)
![Steam](https://img.shields.io/badge/source-Steam%20owned%20copy-1b2838)
![Status](https://img.shields.io/badge/distribution-source%20only-f59e0b)

## Project Overview

This project runs the Steam version of the Farming Simulator 25 dedicated server
on a Linux host by combining Docker, SteamCMD, the real Linux Steam client,
GE-Proton, Xvfb, x11vnc, and noVNC.

The goal is to make a Linux-hosted FS25 server reproducible without baking game
files, savegames, mods, or Steam credentials into the repository or image.

## At A Glance

| Item | Value |
|---|---|
| Distribution model | Source and build instructions only |
| Public image | Not provided as an official artifact |
| Game files | Downloaded locally by the end user through SteamCMD |
| Admin UI | HTTP on a trusted LAN by default |
| Steam requirement | Real Steam account that owns FS25 |
| Host target | Linux, Docker, x86_64 |

## Important Legal/Distribution Note

This repository is automation only. It does not include Farming Simulator 25,
Steam credentials, savegames, mods, or DRM/ownership-bypass tooling.

Official project stance:

- This repository is intended to be published as source code and documentation.
- End users build the image locally with `./fs25ctl.sh build`.
- No official public prebuilt Docker image is provided by default.

You must own Farming Simulator 25 on Steam. Do not publish or redistribute:

- FS25 game files, DLLs, EXEs, GAR/data archives, or Steam depot contents
- Steam session files or sentry files
- Real server configs, admin passwords, or savegames
- Mods unless each mod's license explicitly allows redistribution

Farming Simulator is owned by GIANTS Software. Steam is owned by Valve. This
project is unofficial and not affiliated with either company.

## Requirements

- Linux host with Docker Engine and Docker Compose v2
- x86_64/amd64 host
- A Steam account that owns Farming Simulator 25
- Enough disk space for FS25, Proton, the prefix, saves, mods, and backups
  Practical floor: plan for at least 70 GB
- Network controls for the exposed admin surfaces
  VNC and noVNC should be LAN-only, VPN-only, or behind firewall rules

Needs confirmation on other hosts:

- Whether `privileged: true` is strictly required
- Whether hard-coded group IDs `109` and `44` match the host's render/video groups
- Whether every deployment needs TLS exposure on the web panel

## How It Works

The image installs system dependencies, SteamCMD, and the Linux Steam client. It
does not include FS25 server files.

At runtime:

1. `init-proton.sh` downloads GE-Proton into the persistent `proton/` volume if needed.
2. `steamcmd-download.sh` downloads the Windows FS25 app into `game/`.
3. `run-server.sh` starts Xvfb, x11vnc, and the real Linux Steam client.
4. Proton is wired to the real Steam client with `WINEDLLOVERRIDES=lsteamclient=b`.
5. `dedicatedServer.exe` is launched through GE-Proton.
6. The FS25 web manager then starts `FarmingSimulator2025Game.exe -server` when a savegame is started from the web panel.

Critical rule:

- Launch `dedicatedServer.exe` only.
  Do not launch `FarmingSimulator2025Game.exe` directly.

## Quick Start

```bash
git clone <your-repo-url> fs25-dedicated-proton
cd fs25-dedicated-proton

./fs25ctl.sh init
$EDITOR .env
./fs25ctl.sh preseed
./fs25ctl.sh build
./fs25ctl.sh up
./fs25ctl.sh logs
```

On first boot, Steam may require an interactive GUI login through noVNC:

```text
http://<server-ip>:6080
```

Then open the FS25 web admin panel, sign in, and start or load a savegame. The
game child process is spawned by `dedicatedServer.exe` after that step.

Once the savegame is running, verify the full stack:

```bash
./fs25ctl.sh verify
```

## Configuration

Configuration lives in `.env`. Copy `.env.example` to `.env` with:

```bash
./fs25ctl.sh init
```

The most important variables are:

- `STEAM_USERNAME`
  Steam account name that owns FS25
- `STEAMCMD_VALIDATE`
  Optional `+validate` for a full SteamCMD file verification
- `TZ`
  Container timezone
- `FS25_GAME_PORT`
  Host port for game traffic
- `FS25_WEB_PORT`
  Host HTTP port for the FS25 web panel
- `FS25_VNC_PORT`
  Host VNC port for the Xvfb desktop
- `FS25_NOVNC_PORT`
  Host noVNC port
- `FS25_PROTON_VERSION`
  Optional pinned Proton version
- `FS25_SECOND_PROTON_VERSION`
  Optional second Proton build to download for comparison testing
- `FS25_SECOND_PROTON_SOURCE`
  Source for the secondary Proton build: `ge` or `valve`

The public flow intentionally does not take a Steam password in `.env`.

## Ports

Default published ports:

| Service | Host port | Container port |
|---|---:|---:|
| FS25 game traffic | `10823/tcp+udp` | `10823/tcp+udp` |
| Web admin panel HTTP | `8076/tcp` | `8080/tcp` |
| VNC | `5900/tcp` | `5900/tcp` |
| noVNC | `6080/tcp` | `6080/tcp` |

If these conflict with other services, change them in `.env` and recreate the stack.

## Volumes

These directories are bind-mounted and intentionally ignored by Git:

| Host path | Container path | Purpose |
|---|---|---|
| `steamcmd-config/` | `/data/steamcmd-config` | SteamCMD session state |
| `steam-client/` | `/data/steam-client` | Steam GUI install and login cache |
| `game/` | `/data/game` | Steam-downloaded FS25 files |
| `savegame/` | `/data/savegame` | Dedicated server configs and saves |
| `mods/` | `/data/mods` | FS25 mod zip files |
| `proton/` | `/data/proton` | GE-Proton runtime |
| `proton_pfx/` | `/data/proton_pfx` | Proton compat prefix |
| `logs/` | `/data/logs` | Local diagnostics |
| `backups/` | `n/a` | Archives created by `./fs25ctl.sh backup` |

## Mods, Savegames, And Config Persistence

FS25 reads and writes its active profile under the Proton prefix:

```text
proton_pfx/pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025/
```

At startup, the runtime links or seeds:

- `mods/` into the FS25 profile
- `dedicatedServer.xml`, `dedicatedServerConfig.xml`, and `modsSettings.xml`
  from `savegame/`
- `savegameN/` directories into the active Wine/Proton environment

On clean shutdown, modified saves are synced back to `savegame/`. Hard kills,
OOMs, and host crashes can bypass that sync, so regular backups matter:

```bash
./fs25ctl.sh backup
```

## Web Admin Panel Access

Default panel URLs:

```text
http://<server-ip>:8076
```

The admin password is controlled by your local FS25 dedicated server config in
`savegame/dedicatedServer.xml`.

The panel is served by `dedicatedServer.exe`. Starting a savegame from the panel
causes the manager to spawn `FarmingSimulator2025Game.exe -server`.

## Docker Image And Build Details

The image is based on `steamcmd/steamcmd:debian-12` and installs:

- SteamCMD and the Linux Steam client
- Xvfb, x11vnc, DBus, and utility packages
- Python for the TCP forwarder helper

The image copies only project scripts and does not bake FS25 server files into
the image. Users obtain their own game files locally through SteamCMD into the
`game/` bind mount.

Distribution policy:

- Build locally from source.
- Do not assume a published image exists or will be maintained.
- Treat any personal/private image tags as local deployment artifacts, not public release artifacts.

Build and run commands:

```bash
./fs25ctl.sh build
./fs25ctl.sh up
./fs25ctl.sh restart
./fs25ctl.sh down
```

## Troubleshooting

Start with:

```bash
./fs25ctl.sh verify
docker compose logs --tail 200 fs25-linux
```

Common problem areas:

- Steam GUI login not completed
- Broken Steam bridge to `steamclient.so`
- `dedicatedServer.exe` running but `FarmingSimulator2025Game.exe -server` missing
- Proton prefix corruption
- Exposed or conflicting admin ports

More detail lives in [docs/troubleshooting.md](/docker_data/fs25-linux/docs/troubleshooting.md).

## Security Notes

Do not commit or publish:

- `.env`
- `steamcmd-config/`
- `steam-client/`
- `game/`
- `savegame/`
- `mods/`
- `proton/`
- `proton_pfx/`
- `logs/`
- `backups/`

If a secret, session file, or real admin config is ever committed or baked into
an image layer, rotate it even if it is later removed.

See [SECURITY.md](/docker_data/fs25-linux/SECURITY.md),
[docs/security.md](/docker_data/fs25-linux/docs/security.md), and
[docs/release-checklist.md](/docker_data/fs25-linux/docs/release-checklist.md).

## Development Notes

Useful commands:

```bash
./fs25ctl.sh init
./fs25ctl.sh preseed
./fs25ctl.sh build
./fs25ctl.sh up
./fs25ctl.sh logs
./fs25ctl.sh verify
./fs25ctl.sh update
./fs25ctl.sh validate
./fs25ctl.sh backup
./fs25ctl.sh shell
```

Supporting docs:

- [docs/architecture.md](/docker_data/fs25-linux/docs/architecture.md)
- [docs/setup.md](/docker_data/fs25-linux/docs/setup.md)
- [docs/steam-login.md](/docker_data/fs25-linux/docs/steam-login.md)
- [docs/operations.md](/docker_data/fs25-linux/docs/operations.md)
- [docs/troubleshooting.md](/docker_data/fs25-linux/docs/troubleshooting.md)
- [docs/release-audit-report.md](/docker_data/fs25-linux/docs/release-audit-report.md)
- [docs/release-checklist.md](/docker_data/fs25-linux/docs/release-checklist.md)

## Known Limitations

- First boot can require interactive Steam login through noVNC/VNC.
- The runtime depends on a real Linux Steam client; this is not a headless Steam-free flow.
- Save synchronization back to `savegame/` is strongest on clean shutdown, not crash scenarios.
- Portability of `privileged: true` and fixed group IDs is not fully verified across hosts.
- Host-side TLS publishing is not enabled by default; this repo assumes simple LAN HTTP admin access.
- A public prebuilt image is intentionally not part of the default release model.
- Mod redistribution rights are outside the scope of this repository and must be reviewed per mod.
