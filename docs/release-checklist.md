# Public Release Checklist

Use this checklist before pushing to a public remote, creating a release archive,
or deciding whether to publish a Docker image.

Recommended default for this project:

- Publish source and build instructions.
- Have end users build locally.
- Do not publish an official prebuilt image unless you intentionally accept the
  maintenance and security surface that comes with it.

## Source Tree

- [ ] `git status --short` shows only intentional source/doc changes.
- [ ] `.env` is not tracked.
- [ ] Runtime directories are not tracked: `game/`, `savegame/`, `mods/`,
  `steam-client/`, `steamcmd-config/`, `proton/`, `proton_pfx/`, `logs/`,
  `backup/`, `backups/`.
- [ ] No screenshots, logs, savegames, admin XMLs, Steam session files, FS25
  binaries, mods, or archives are included in the public source.
- [ ] `.env.example` contains placeholders only.

## Git History

- [ ] Review history for deleted private paths:

```bash
git log --all --name-status -- .env game savegame mods steam-client steamcmd-config proton proton_pfx logs backup backups
```

- [ ] If history contains secrets or private operational details, rotate affected
  credentials and either rewrite history before first public push or create a
  fresh sanitized public repository.
- [ ] Do not rely on `.gitignore` as proof that a file was never committed.

## Secret And Privacy Scan

- [ ] Run at least one secret scanner if available:

```bash
gitleaks detect --source . --redact
trufflehog git file://. --only-verified
```

- [ ] Manually review FS25 XML configs, docs, screenshots, logs, and backups
  before sharing any output.
- [ ] Do not publish usernames, emails, hostnames, IPs, server names, admin
  passwords, Steam/GIANTS credentials, activation data, or local paths.

## Docker Context And Image

- [ ] Build from a clean context:

```bash
docker build --progress=plain -t fs25-dedicated-proton:release-audit .
```

- [ ] Inspect metadata and history:

```bash
docker image inspect fs25-dedicated-proton:release-audit
docker history --no-trunc fs25-dedicated-proton:release-audit
```

- [ ] Inspect filesystem contents:

```bash
docker run --rm --entrypoint sh fs25-dedicated-proton:release-audit -c 'find /data /home/steam /usr/local/bin -maxdepth 4 -type f -print'
```

- [ ] Confirm the image does not contain FS25 game files, mods, savegames, Steam
  auth/session files, `.env`, private XML config, Proton prefixes, screenshots,
  or logs.
- [ ] If secrets are found in image layers, rebuild from a clean context and
  rotate affected credentials.
- [ ] If you do not plan to publish an image, record that the official
  distribution model is source only and local builds only.

## Legal And Redistribution

- [ ] Do not redistribute FS25 game files or Steam depot contents.
- [ ] Do not redistribute Steam credentials/session state.
- [ ] Do not redistribute mods unless every mod license permits it.
- [ ] State clearly that users must own FS25 on Steam.
- [ ] State clearly that this project is unofficial and not affiliated with
  GIANTS Software or Valve.

## Runtime Verification

- [ ] Validate shell syntax:

```bash
bash -n fs25ctl.sh entrypoint.sh preseed.sh scripts/*.sh
```

- [ ] Validate Compose rendering:

```bash
docker compose --env-file .env.example config >/tmp/fs25-compose-config.yml
```

- [ ] Verify a configured local runtime:

```bash
./fs25ctl.sh build
./fs25ctl.sh restart
./fs25ctl.sh verify
```

Document any checks that could not be run.
