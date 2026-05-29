# Contributing

Thanks for helping make FS25 Linux server hosting easier.

## Ground Rules

- Do not add game files, Steam session files, savegames, mods, or credentials to
  the repository.
- Keep the default path real-Steam-client only.
- Prefer small, reproducible scripts over one-off manual steps.
- Update docs when changing setup, ports, volumes, or verification behavior.

## Local Checks

Before opening a pull request:

```bash
bash -n fs25ctl.sh entrypoint.sh preseed.sh scripts/*.sh
docker compose config >/dev/null
./fs25ctl.sh verify
```

`./fs25ctl.sh verify` requires a running configured server, so document if you
could not run it.
