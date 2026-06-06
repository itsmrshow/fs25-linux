# Steam Login Guide

This project uses two Steam surfaces:

- SteamCMD downloads or updates the Windows FS25 game files.
- The Linux Steam GUI client stays logged in so Proton can supply valid Steam
  auth to the dedicated server process.

Both are required for the public real-Steam-client flow.

## SteamCMD Preseed

Run:

```bash
./fs25ctl.sh preseed
```

This stores SteamCMD session state in `steamcmd-config/`. Your password is not
written to disk by this project.

Re-run this command if Steam invalidates the token, commonly after a password
change, long inactivity, or Steam Guard reset.

## Steam GUI Login

The container starts an Xvfb desktop with x11vnc. noVNC exposes it on the host:

```text
http://<server-ip>:6080
```

Use this only when Steam asks for interactive login or 2FA. After a successful
login, Steam state is persisted in `steam-client/`.

## How Proton Uses Steam

The launch script links:

```text
/home/steam/.steam/sdk64/steamclient.so
```

to:

```text
/data/steam-client/.steam/debian-installation/linux64/steamclient.so
```

It then launches FS25 with:

```text
WINEDLLOVERRIDES=lsteamclient=b
```

That makes Proton use its builtin `lsteamclient` bridge while loading the real
Linux Steam client library.

## Useful Checks

```bash
./fs25ctl.sh verify
docker compose logs -f fs25-linux
```

`./fs25ctl.sh verify` is a full runtime check, not just a web-panel check. It
expects a savegame to have been started from the FS25 web UI so that
`FarmingSimulator2025Game.exe -server` is running and port `10823` is active.

Inside the container, the expected bridge path is:

```bash
docker exec fs25-linux readlink -f /home/steam/.steam/sdk64/steamclient.so
```

Expected:

```text
/data/steam-client/.steam/debian-installation/linux64/steamclient.so
```
