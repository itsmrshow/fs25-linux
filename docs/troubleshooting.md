# Troubleshooting

Start with:

```bash
./fs25ctl.sh verify
docker compose logs --tail 200 fs25-linux
```

Review logs before sharing them. They may contain server names, player metadata,
host details, or operational paths.

## Web UI Works But Players Cannot Join

The Web UI is `dedicatedServer.exe`. The actual game server is
`FarmingSimulator2025Game.exe -server`, spawned by the manager after a savegame
is started from the Web UI.

Check both:

```bash
docker exec fs25-linux ps -ef | grep -E 'dedicatedServer|FarmingSimulator2025Game' | grep -v grep
```

If only `dedicatedServer.exe` is present, inspect the latest game log under the
Proton profile and check Steam auth.

## Error 8 Or Master Server Auth Failure

This usually means FS25 could not obtain valid Steam auth.

Check the Steam bridge:

```bash
docker exec fs25-linux readlink -f /home/steam/.steam/sdk64/steamclient.so
```

Expected:

```text
/data/steam-client/.steam/debian-installation/linux64/steamclient.so
```

Then check that Steam is logged in through noVNC:

```text
http://<server-ip>:6080
```

If needed, complete the Steam GUI login, then restart:

```bash
./fs25ctl.sh restart
```

## Steam Login Readiness Is Stale

The runtime truncates the persistent Steam UI login log before launching Steam.
This prevents an old `SetLoginState: Success` line from making startup continue
before Steam has authenticated in the current boot.

If startup still races Steam auth, check:

```bash
docker compose logs --tail 300 fs25-linux
```

Look for the Steam readiness messages and the dedicated-server launch point.

## Steam Installer Prompt Appears

The launch script prefers:

```text
/data/steam-client/.steam/debian-installation/steam.sh
```

If it is missing, Steam may fall back to the distro launcher and show an
installer prompt. Let Steam install through noVNC once, then restart:

```bash
./fs25ctl.sh restart
```

## Web UI Port Does Not Respond

Default URLs:

```text
http://<server-ip>:8076
```

Inside the container, the forwarders listen on `8080` and `8443`. By default,
only the HTTP listener is published on the host. The FS25 panel still listens
behind those on local Wine ports.

Check published ports:

```bash
docker compose ps
docker compose --env-file .env config | sed -n '/ports:/,/volumes:/p'
```

If another service uses a default port, edit `.env`:

```dotenv
FS25_GAME_PORT=10823
FS25_WEB_PORT=8076
FS25_VNC_PORT=5900
FS25_NOVNC_PORT=6080
```

Then recreate:

```bash
./fs25ctl.sh restart
```

## SteamCMD Token Expired

Run:

```bash
./fs25ctl.sh preseed
./fs25ctl.sh update
```

The preseed flow refreshes SteamCMD session state in `steamcmd-config/`.

## Reset The Proton Prefix

Stop the stack and move the prefix aside:

```bash
./fs25ctl.sh down
mv proton_pfx "proton_pfx.bak.$(date +%Y%m%d-%H%M%S)"
./fs25ctl.sh up
```

This keeps game files, saves, mods, and Steam auth. The next launch will
reinitialize the Proton prefix.

## Saves Did Not Persist After A Crash

The active save directories live inside the Proton prefix while the game is
running. On clean shutdown, `run-server.sh` syncs them back to `savegame/`.

A hard kill, OOM, or host crash can bypass that sync. Keep regular backups:

```bash
./fs25ctl.sh backup
```

## VNC Or noVNC Is Exposed

VNC and noVNC expose the Steam desktop. If the host is internet-facing, restrict
ports `5900` and `6080` with a firewall, VPN, or SSH tunnel. Do not leave them
open to the public internet.
