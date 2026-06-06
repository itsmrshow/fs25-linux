# Security Policy

## Supported Use

This project provides automation for running the Steam version of Farming
Simulator 25 in a local Docker/GE-Proton environment. It does not provide game
files, Steam credentials, GIANTS credentials, license data, Steam emulators, or
ownership-bypass tooling.

Users must own Farming Simulator 25 on Steam and download their own game files
locally.

Default release stance:

- Publish source and documentation.
- Have end users build locally.
- Do not assume a public prebuilt image is part of the supported release model.

## Reporting A Vulnerability

Please open a private security advisory or contact the maintainer privately if
you find a vulnerability that could expose credentials, Steam sessions, admin
passwords, save data, or host access. Do not publish proof-of-concept details
that include real secrets, hostnames, IPs, usernames, server names, screenshots,
or logs.

## Sensitive Local Paths

Never commit or publish these local paths:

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

These paths may contain Steam session files, FS25 proprietary files, admin
passwords, savegames, screenshots, player/server metadata, logs, mods, or
runtime state.

## Credential Handling

This project should not store a Steam password in `.env`. SteamCMD and the Steam
GUI collect credentials interactively. Session files are persisted locally in
`steamcmd-config/` and `steam-client/`; treat both directories as sensitive.

If a secret or session file is ever committed, uploaded, shared, or baked into a
Docker layer, rotate it even if it is later removed.

## Network Exposure

By default, Compose publishes game/admin ports on the host. VNC and noVNC expose
the Steam desktop and should be limited to a trusted LAN, VPN, SSH tunnel, or
firewall allowlist.

Protect these ports before using an internet-facing host:

- `10823/tcp+udp`
- `8076/tcp`
- `5900/tcp`
- `6080/tcp`

## Public Release Checks

Before publishing, follow `docs/release-checklist.md` and review
`docs/release-audit-report.md`.
