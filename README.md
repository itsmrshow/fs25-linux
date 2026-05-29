# FS25 Dedicated Server on Linux with Docker and GE-Proton

Run the Steam version of the Farming Simulator 25 dedicated server on a Linux
host using Docker, SteamCMD, the real Steam client, noVNC, and GE-Proton.

This project does not include Farming Simulator 25, game files, Steam
credentials, savegames, or mods. You must own FS25 on Steam. Game files are
downloaded locally into your own Docker volume.

## What This Provides

- A Docker image based on `steamcmd/steamcmd:debian-12`
- GE-Proton setup in a persistent volume
- SteamCMD game download/update flow
- Headless Steam GUI access through VNC/noVNC for login
- Dedicated Server Web UI on HTTP/TLS ports
- A repeatable `fs25ctl.sh` operator command for setup, updates, verification,
  logs, and backups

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

On first boot, Steam may require an interactive login. Open noVNC at:

```text
http://<server-ip>:6080
```

After Steam login completes, verify the stack:

```bash
./fs25ctl.sh verify
```

## Default Ports

| Service | Host port | Container port |
|---|---:|---:|
| FS25 game traffic | `10823/tcp+udp` | `10823/tcp+udp` |
| Dedicated Server Web UI | `8076/tcp` | `8080/tcp` |
| Dedicated Server Web UI TLS | `8443/tcp` | `8443/tcp` |
| VNC | `5900/tcp` | `5900/tcp` |
| noVNC | `6080/tcp` | `6080/tcp` |

Change host ports in `.env` if they conflict with existing services.

## Documentation

- [Setup Guide](docs/setup.md)
- [Steam Login Guide](docs/steam-login.md)
- [Operations Guide](docs/operations.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Security Notes](docs/security.md)
- [Architecture](docs/architecture.md)

## Common Commands

```bash
./fs25ctl.sh init       # create local folders and .env if missing
./fs25ctl.sh preseed    # one-time SteamCMD login/token setup
./fs25ctl.sh build      # build image
./fs25ctl.sh up         # start services
./fs25ctl.sh verify     # prove the game server is actually running
./fs25ctl.sh logs       # follow container logs
./fs25ctl.sh update     # update game files and recreate stack
./fs25ctl.sh backup     # archive savegame/ and mods/
./fs25ctl.sh down       # stop services
```

## Runtime Volumes

These folders are intentionally ignored by git:

| Folder | Purpose |
|---|---|
| `game/` | Steam-downloaded FS25 files |
| `steamcmd-config/` | SteamCMD auth/session files |
| `steam-client/` | Steam GUI install and login cache |
| `proton/` | Downloaded GE-Proton runtime |
| `proton_pfx/` | Proton compat prefix |
| `savegame/` | Dedicated server configs and saves |
| `mods/` | FS25 mod zip files |
| `logs/` | Local logs and diagnostics |
| `backups/` | Backup archives from `fs25ctl.sh backup` |

## Licensing and Boundaries

This repo contains automation for running software you already own. It does not
ship game binaries, Steam credentials, Steam emulators, or ownership-bypass
components.

Farming Simulator is owned by GIANTS Software. Steam is owned by Valve. This
project is unofficial and not affiliated with either company.
