# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

FS25 dedicated server on Linux using Docker, GE-Proton, and a real Steam client (no emulators). The server runs inside a Wine/Proton prefix; a headless Xvfb session + x11vnc allows interactive Steam GUI login on first boot.

## Architecture

### Container startup sequence
1. Xvfb on display `:99`
2. x11vnc (port 5900) for interactive Steam login
3. Linux Steam GUI client (background, persistent login via volume)
4. `dedicatedServer.exe` via GE-Proton — this is the **web panel manager**, not the game server
5. `FarmingSimulator2025Game.exe -server` is spawned by the manager when an admin starts a savegame from the panel

**Critical constraint**: `run-server.sh` launches only `dedicatedServer.exe`. Launching the game exe directly creates an orphan that the manager kills on admin login, causing spawn failures.

### Steam bridge
FS25 requires a real running Linux Steam client. The bridge is:
- Linux steamclient.so linked at `~/.steam/sdk64/steamclient.so` → `.../steam-client/.steam/debian-installation/linux64/steamclient.so`
- `WINEDLLOVERRIDES=lsteamclient=b` forces Proton to use the builtin lsteamclient bridge

### Volume layout
| Host path | Container path | Purpose |
|---|---|---|
| `game/` | `/data/game` | Steam-downloaded FS25 files |
| `savegame/` | `/data/savegame` | dedicatedServer.xml + savegame{N}/ dirs |
| `mods/` | `/data/mods` | FS25_*.zip mod files |
| `proton/` | `/data/proton` | GE-Proton runtime (persists across rebuilds) |
| `proton_pfx/` | `/data/proton_pfx` | Proton compat prefix (initialized on first run) |
| `steam-client/` | `/data/steam-client` | Steam GUI install and login cache |
| `steamcmd-config/` | `/data/steamcmd-config` | SteamCMD auth/session files |
| `logs/` | `/data/logs` | Diagnostics |

### Web UI forwarding
The FS25 web panel binds inside Wine. Startup script runs `tcp-forward.py` to forward host ports 8076→8080 and 8443→8445 so the compose port mappings work.

### Key file roles
- `entrypoint.sh` — container dispatcher: `init`, `steamcmd-download`, `server` (default), `shell`
- `scripts/init-proton.sh` — downloads GE-Proton, restores steamclient64.dll, forces prefix refresh
- `scripts/run-server.sh` — sets up display, Steam symlinks, VNC, mod symlinks, copies savegames into Wine prefix on start and syncs them back to host volume on clean shutdown, launches dedicatedServer.exe
- `scripts/steamcmd-download.sh` — runs SteamCMD to download/update FS25
- `fs25ctl.sh` — operator wrapper: init, build, up, down, restart, logs, shell, update, validate, verify, backup
- `preseed.sh` — one-time SteamCMD credential/token setup

## Common Commands

```bash
./fs25ctl.sh init        # create dirs + .env from .env.example
./fs25ctl.sh preseed     # one-time SteamCMD auth setup
./fs25ctl.sh build       # build docker image
./fs25ctl.sh up          # start fs25-linux + noVNC
./fs25ctl.sh verify      # check processes, ports, logs, Steam bridge
./fs25ctl.sh logs        # follow container logs
./fs25ctl.sh update      # SteamCMD update + recreate stack
./fs25ctl.sh backup      # archive savegame/ + mods/
./fs25ctl.sh shell       # interactive shell in running container

# Direct docker compose
docker compose build fs25-linux
docker compose up -d fs25-linux novnc
docker compose logs -f fs25-linux

# Inside the container (after shell)
docker compose exec fs25-linux bash
```

## Rules

These rules apply to every task in this project unless explicitly overridden.
Bias: caution over speed on non-trivial work. Use judgment on trivial tasks.

**Rule 1 — Think Before Coding**: State assumptions explicitly. If uncertain, ask rather than guess. Push back when a simpler approach exists. Stop when confused.

**Rule 2 — Simplicity First**: Minimum code that solves the problem. Nothing speculative. No features beyond what was asked. No abstractions for single-use code.

**Rule 3 — Surgical Changes**: Touch only what you must. Clean up only your own mess. Don't "improve" adjacent code, comments, or formatting. Match existing style.

**Rule 4 — Goal-Driven Execution**: Define success criteria. Loop until verified. Don't follow steps. Define success and iterate independently.

**Rule 5 — Token budgets are not advisory**: Per-task: 4,000 tokens. Per-session: 30,000 tokens. If approaching budget, summarize and start fresh. Surface the breach.

**Rule 6 — Read before you write**: Before adding code, read exports, immediate callers, shared utilities. If unsure why code is structured a certain way, ask.

**Rule 7 — Checkpoint after every significant step**: Summarize what was done, what's verified, what's left. Don't continue from a state you can't describe back. Stop and restate.

**Rule 8 — Fail loud**: "Completed" is wrong if anything was skipped silently. "Tests pass" is wrong if any were skipped. Default to surfacing uncertainty, not hiding it.

**Rule 9 — Commit Changes**: When you finish working on something, commit the changes so we have history over time. If the changes are not worth committing, write about them in the ACTIVE_CONTEXT.md.
