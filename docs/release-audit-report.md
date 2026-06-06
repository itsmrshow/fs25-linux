# Release Audit Report

Audit date: 2026-06-06

Status: **Needs remediation before public release**

This report is based on a redacted, read-only sweep of the Git working tree,
Git history, Docker Compose config, and the locally built Docker image. No full
secret values were printed or recorded here.

## Executive Summary

The tracked source tree is close to public-release shape, but this checkout is
not safe to publish as-is. The repo root contains ignored live runtime state:
Steam session files, FS25 game files, save/config data, mods, Proton prefixes,
logs, screenshots, and backups. These are ignored today, but ignored does not
mean safe if an archive, Docker context, image layer, or old Git history includes
them.

Git history previously contained deleted `.omc/` local-agent planning artifacts.
That path has since been removed from history and is no longer a release blocker
by itself.

The local Docker image did not appear to contain FS25 game files, savegames,
mods, Steam credentials, or live config. It contained the expected base image
content plus copied project scripts and empty `/data` directories.

## Sensitive Findings, Redacted

Working tree live/private files are present but ignored:

| Path or category | Issue type |
|---|---|
| `.env` | Live environment config |
| `steamcmd-config/` | SteamCMD auth/session state |
| `steam-client/` | Steam GUI auth/session state |
| `game/` | Steam-downloaded proprietary FS25 files |
| `savegame/` | Server config, saves, screenshots, player/server metadata |
| `mods/` | Third-party mod archives, redistribution rights unknown |
| `proton/`, `proton_pfx/`, `proton_pfx_webui/`, backup prefixes | Runtime compatibility layers and copied runtime state |
| `logs/`, `backup/`, `backups/` | Logs and archives that may contain private metadata |

Redacted line-level findings in ignored live config:

| File | Lines | Issue type |
|---|---:|---|
| `.env` | 6 | Steam account/config value |
| `savegame/dedicatedServer.xml` | 3-8, 10, 17 | FS25 dedicated-server identity/password/admin/config fields |
| `savegame/dedicatedServerConfig.xml` | 4-6, 9, 19 | FS25 server/admin/config fields |
| `steamcmd-config/config/config.vdf` | 729, 733, 751 | Steam auth/session metadata |
| `steam-client/.steam/debian-installation/config/loginusers.vdf` | 5, 7, 10 | Steam login/session metadata |
| `steamcmd-config/**/ssfn*` | file-level | Steam sentry/session file |

If any of the above were ever committed, uploaded, shared, or baked into an
image, rotate the affected credentials or session state even after removal.

## Git History Findings

Current tracked tree check:

- No tracked files were found under `game/`, `savegame/`, `mods/`,
  `steam-client/`, `steamcmd-config/`, `proton/`, `proton_pfx/`, `logs/`,
  `backup/`, or `backups/`.
- No tracked `.env` file was found.

History path check:

- Runtime/proprietary paths above were not found as committed paths in the
  checked history.
- `.omc/**` local-agent planning artifacts were previously present in history,
  but have since been removed.

## Docker Image Findings

Local image reviewed: `fs25-dedicated-proton:local`.

Verified metadata:

- Base image lineage: `steamcmd/steamcmd:debian-12`
- Runtime user: `steam`
- Working directory: `/home/steam`
- Entrypoint: `tini` -> `entrypoint.sh`
- Default command: `server`
- Project files copied into image: `entrypoint.sh` and `scripts/`
- Runtime data directories under `/data` were empty in the image scan.

Package snapshot from the image included:

- `steam`, `steamcmd`, `tini`
- `xvfb`, `x11vnc`, `dbus-x11`
- `python3`, `curl`, `ca-certificates`
- `libvulkan1`, `mesa-vulkan-drivers`

Image filesystem scan did not show `.env`, Steam auth files, FS25 binaries,
savegames, mods, or Proton prefixes baked into the image. Image history showed
the expected package installation and `COPY` of project scripts only.

Residual image notes:

- Standard Debian/apt logs exist inside the image.
- No `gitleaks`, `trufflehog`, `detect-secrets`, `trivy`, `grype`, `syft`,
  `shellcheck`, or `hadolint` tools were installed on the audit host.
- If any future image is built with a dirty context or changed Dockerfile, repeat
  the image scan and rebuild from a clean context if anything sensitive appears.

## FS25 Container Architecture Summary

The image bakes only OS dependencies, Steam/SteamCMD tooling, the entrypoint, and
project scripts. It does not bake the FS25 server files. FS25 files are obtained
with SteamCMD into the `game/` bind mount at runtime/update time.

Runtime starts Xvfb on display `:99`, exposes that display with x11vnc, launches
the real Linux Steam client, links Proton's Steam bridge to the real Steam client
library, starts TCP forwarders for the FS25 web panel, and launches only
`dedicatedServer.exe` through GE-Proton. The manager process serves the web UI
and starts `FarmingSimulator2025Game.exe -server` when a savegame is started
from the panel.

Persistent state lives in bind-mounted directories:

- SteamCMD session state: `steamcmd-config/`
- Steam GUI install/session state: `steam-client/`
- FS25 game files: `game/`
- Config/saves: `savegame/`
- Mods: `mods/`
- GE-Proton: `proton/`
- Proton compat prefix: `proton_pfx/`
- Logs/backups: `logs/`, `backups/`

## Proprietary Redistribution Concerns

Do not publish or redistribute:

- FS25 game files from `game/`
- FS25 PDFs, DLLs, EXEs, GAR/data archives, cert/key material, or Steam depot
  files
- Steam session/auth files from `steamcmd-config/` or `steam-client/`
- Savegames, screenshots, logs, or dedicated-server XML configs
- Mods unless each mod's license permits redistribution
- Built images that include any mounted runtime state

The public repo should contain automation only. Users must own FS25 on Steam and
download their own files locally.

Recommended distribution stance:

- Publish source, scripts, and documentation.
- Have end users build locally with `./fs25ctl.sh build`.
- Do not treat a prebuilt Docker image as an official public artifact unless it
  is rebuilt from a clean clone and scanned again immediately before release.

## README And Documentation Plan

Recommended README structure:

1. Project promise and boundaries: verified.
2. Requirements: Docker Compose v2, Steam account that owns FS25, disk space,
   Linux host; some hardware/group assumptions are **Needs confirmation**.
3. Quick start: verified from scripts.
4. Ports and volumes: verified from Compose; admin exposure risk documented.
5. Architecture summary: verified from Dockerfile, Compose, and scripts.
6. Security and legal boundaries: verified from audit findings.
7. Troubleshooting and operations links: verified from docs/scripts.

Uncertain items to mark **Needs confirmation** until tested on another host:

- Whether `privileged: true` is strictly required.
- Whether hard-coded group IDs `109` and `44` are portable.
- Minimum CPU/RAM/disk requirements beyond observed local defaults.
- Whether TLS web UI exposure is needed for all users.

## Required Manual Actions Before Publishing

1. Rotate any Steam/session/admin credentials if any private values were ever
   committed, uploaded, screenshotted, or included in an image.
2. Run a real secret scanner and image scanner if available.
3. Build from a clean clone/context and inspect the resulting image before
   publishing.
4. Review mod redistribution rights before sharing any mod pack or example.
5. Confirm network exposure defaults are acceptable for public users.
6. Decide whether to publish source only or also publish an image. Current
   recommendation: source only.

## Exact Validation Commands

Run from the repo root:

```bash
git status --short
bash -n fs25ctl.sh entrypoint.sh preseed.sh scripts/*.sh
docker compose --env-file .env.example config >/tmp/fs25-compose-config.yml
git ls-files | rg '(^|/)(game|savegame|mods|steam-client|steamcmd-config|proton|proton_pfx|logs|backup|backups)(/|$)|(^|/)\.env$|\.(exe|dll|gar|zip|pem|key|png|log)$' && false || true
git log --all --name-status -- .omc .env game savegame mods steam-client steamcmd-config proton proton_pfx logs backup backups
docker build --progress=plain -t fs25-dedicated-proton:release-audit .
docker image inspect fs25-dedicated-proton:release-audit
docker history --no-trunc fs25-dedicated-proton:release-audit
docker run --rm --entrypoint sh fs25-dedicated-proton:release-audit -c 'find /data /home/steam /usr/local/bin -maxdepth 4 -type f -print'
```

Optional tools if installed:

```bash
gitleaks detect --source . --redact
trufflehog git file://. --only-verified
trivy image fs25-dedicated-proton:release-audit
syft fs25-dedicated-proton:release-audit
grype fs25-dedicated-proton:release-audit
shellcheck fs25ctl.sh entrypoint.sh preseed.sh scripts/*.sh
```
