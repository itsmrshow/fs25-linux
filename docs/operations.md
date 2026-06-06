# Operations Guide

## Start and Stop

```bash
./fs25ctl.sh up
./fs25ctl.sh down
./fs25ctl.sh restart
```

## Logs

```bash
./fs25ctl.sh logs
```

The FS25 game log is written inside the Proton profile at:

```text
proton_pfx/pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025/
```

The Dedicated Server Web UI writes logs under:

```text
proton_pfx/pfx/drive_c/users/steamuser/Documents/My Games/FarmingSimulator2025/dedicated_server/logs/
```

## Verify Runtime Health

```bash
./fs25ctl.sh verify
```

Run this after setup, updates, host reboots, and any Steam login changes.

## Update FS25

```bash
./fs25ctl.sh update
```

If files may be corrupted or Steam changed a depot, run the slower validation:

```bash
./fs25ctl.sh validate
```

## Back Up Saves and Mods

```bash
./fs25ctl.sh backup
```

Backups are written to `backups/` and include `savegame/` and `mods/`.

## Shell Access

```bash
./fs25ctl.sh shell
```

Use shell access for diagnosis only. Persistent state belongs in the host
volumes, not in ad hoc container edits.

## Rebuild Image

```bash
./fs25ctl.sh build
./fs25ctl.sh restart
```

Rebuilding the image does not delete game files, Steam auth, saves, mods,
GE-Proton, or the Proton prefix because those live in ignored bind-mounted
directories.
