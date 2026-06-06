# Security Notes

Also see the top-level `SECURITY.md` and `docs/release-checklist.md`.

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
- `proton_pfx_webui/`
- `logs/`
- `backup/`
- `backups/`

These paths are ignored by `.gitignore`.

## Steam Credentials

This project does not ask you to place a Steam password in `.env`. SteamCMD and
the Steam GUI collect credentials interactively. Session files are stored in
local volumes.

Treat `steamcmd-config/` and `steam-client/` as sensitive. Back them up only to
places you trust.

If Steam session files, FS25 admin passwords, or other secrets are found in Git
history, rotate them even if the files are later removed. If they are found in a
Docker layer, rebuild from a clean context and rotate affected credentials.

## Network Exposure

Default ports bind on all host interfaces. If your host is internet-facing, put
firewall rules in front of:

- `10823/tcp+udp`
- `8076/tcp`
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

## Public Release

Before publishing source, archives, screenshots, logs, or images, follow
`docs/release-checklist.md`. The public repo should contain automation only, not
FS25 files, Steam state, savegames, mods, private XML config, logs, or backups.

Recommended default: publish source and build instructions, and let end users
build locally instead of distributing a public prebuilt image.
