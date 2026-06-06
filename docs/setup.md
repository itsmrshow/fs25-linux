# Setup Guide

This guide starts from a clean Linux host with Docker installed.

## Requirements

- Docker Engine with Compose v2
- A Steam account that owns Farming Simulator 25
- Enough disk space for FS25, Proton, saves, and mods. Plan for at least 70 GB.
- Open host ports for game/admin access, or custom ports in `.env`
- Firewall, VPN, or trusted-LAN controls for Web UI, VNC, and noVNC access

## 1. Clone and Initialize

```bash
git clone <your-repo-url> fs25-dedicated-proton
cd fs25-dedicated-proton
./fs25ctl.sh init
```

Edit `.env`:

```bash
$EDITOR .env
```

Set at least:

```dotenv
STEAM_USERNAME=your_steam_username
TZ=America/New_York
```

Change ports only if the defaults conflict with something else.

## 2. Preseed SteamCMD

```bash
./fs25ctl.sh preseed
```

You will enter your Steam password and one Steam Guard code inside an
interactive SteamCMD container. The password is not stored. Steam session files
are written to `steamcmd-config/`, which is ignored by git.

## 3. Build and Start

```bash
./fs25ctl.sh build
./fs25ctl.sh up
./fs25ctl.sh logs
```

The first boot downloads GE-Proton, downloads FS25 through SteamCMD, initializes
the Proton prefix, starts Steam, and starts the Dedicated Server Web UI manager
`dedicatedServer.exe`.

## 4. Complete Steam Login if Needed

Open:

```text
http://<server-ip>:6080
```

If Steam asks for login, sign in with the same account from `.env`. This creates
the Steam client session used by Proton to provide auth tickets to FS25.

## 5. Start A Savegame From The Web UI

Open the FS25 web admin panel:

```text
http://<server-ip>:8076
```

Sign in with the admin password from `savegame/dedicatedServer.xml`, then start
or load a savegame. This causes `dedicatedServer.exe` to spawn
`FarmingSimulator2025Game.exe -server`.

## 6. Verify

```bash
./fs25ctl.sh verify
```

Verification checks:

- container health
- Proton `lsteamclient` override
- Steam bridge path
- Steam login cache
- `dedicatedServer.exe`
- `FarmingSimulator2025Game.exe -server`
- UDP `10823`
- latest FS25 log contains `Started network game (10823)`
- latest FS25 log has no known auth/startup error markers

VNC and noVNC expose the Steam desktop. Restrict ports `5900` and `6080` before
using this on an internet-facing host.
