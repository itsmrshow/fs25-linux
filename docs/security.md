# Security Notes

## Secrets and Local State

Do not commit:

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

These paths are ignored by `.gitignore`.

## Steam Credentials

This project does not ask you to place a Steam password in `.env`. SteamCMD and
the Steam GUI collect credentials interactively. Session files are stored in
local volumes.

Treat `steamcmd-config/` and `steam-client/` as sensitive. Back them up only to
places you trust.

## Network Exposure

Default ports bind on all host interfaces. If your host is internet-facing, put
firewall rules in front of:

- `10823/tcp+udp`
- `8076/tcp`
- `8443/tcp`
- `5900/tcp`
- `6080/tcp`

VNC and noVNC are especially sensitive because they expose the Steam desktop.
Prefer LAN-only firewall rules or a VPN.

## Web UI Password

The Dedicated Server Web UI password comes from FS25 config in `savegame/`.
Change it before exposing the Web UI beyond a trusted LAN.

## Backups

`./fs25ctl.sh backup` archives `savegame/` and `mods/`. Review where backups are
stored and copied; savegames may contain player identifiers and server metadata.
