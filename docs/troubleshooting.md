# Troubleshooting

Start with:

```bash
./fs25ctl.sh verify
docker compose logs --tail 200 fs25-linux
```

## Web UI Works but Players Cannot Join

The Web UI is `dedicatedServer.exe`. The actual game server is
`FarmingSimulator2025Game.exe -server`.

Check both:

```bash
docker exec fs25-linux ps -ef | grep -E 'dedicatedServer|FarmingSimulator2025Game' | grep -v grep
```

If only `dedicatedServer.exe` is present, inspect the latest game log under the
Proton profile.

## Error 8 or Master Server Auth Failure

This usually means FS25 could not obtain valid Steam auth.

Check:

```bash
docker exec fs25-linux readlink -f /home/steam/.steam/sdk64/steamclient.so
docker exec fs25-linux grep -n "$STEAM_USERNAME" /data/steam-client/.steam/debian-installation/config/loginusers.vdf
docker compose logs --tail 200 fs25-linux
```

Expected bridge:

```text
/data/steam-client/.steam/debian-installation/linux64/steamclient.so
```

If Steam is not logged in, open noVNC at `http://<server-ip>:6080` and complete
login.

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

## Port Conflict

Edit `.env`:

```dotenv
FS25_GAME_PORT=10823
FS25_WEB_PORT=8076
FS25_WEB_TLS_PORT=8443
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

## Reset the Proton Prefix

Stop the stack and move the prefix aside:

```bash
./fs25ctl.sh down
mv proton_pfx "proton_pfx.bak.$(date +%Y%m%d-%H%M%S)"
./fs25ctl.sh up
```

This keeps game files, saves, mods, and Steam auth.
