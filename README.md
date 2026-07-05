# LinuxPBX Installer

The single installation framework behind every official LinuxPBX deployment
method. One codebase installs LinuxPBX natively, via Docker Compose, or on a
cloud provider — so behaviour, health checks, and upgrades are identical
everywhere.

> **This repo is public on purpose.** You should be able to read exactly what
> runs on your server before it runs. All the heavy lifting lives in
> versioned, signed packages; these scripts orchestrate.

## Install

```bash
curl -fsSL https://linuxpbx.com/install | sudo bash
```

Prefer to inspect first (recommended for any pipe-to-bash):

```bash
wget https://linuxpbx.com/install.sh
less install.sh
sudo bash install.sh
```

Five minutes later you get a URL, an admin login, and a working PBX.

### Non-interactive / automation

Every prompt has a flag or environment variable:

```bash
sudo ./install --native --unattended
# ADMIN_EMAIL=… ADMIN_PASSWORD=… LICENSE_KEY=… PBX_HOSTNAME=pbx.example.com
```

## Methods

| Method | Command | Notes |
|---|---|---|
| Native (recommended) | `./install --native` | Ubuntu 24.04/26.04, Rocky/Alma/RHEL 9+ via signed `.deb`/`.rpm` repos |
| Docker Compose v2 | `./install --docker` | four-service stack; upgrade = `docker compose pull && up -d` |
| Restore / migrate | `./install --restore <archive>` | rebuild a PBX from a backup — also the move-to-new-hardware path |
| Cloud | `install-aws.sh`, `install-azure.sh`, `install-gcp.sh`, `install-lightsail.sh`, `install-digitalocean.sh` | native install + provider metadata (public IP for SIP, firewall guidance) |

## Layout

```
install                 entrypoint (detect → preflight → choose → dispatch)
lib/detect.sh           OS/arch/CPU/RAM/disk/virt/docker/firewall/ports/public-IP
lib/common.sh           logging, prompts, root & non-interactive handling
lib/preflight.sh        minimum-requirements gate (2 vCPU/2 GB/20 GB rec; refuse <1 GB)
install-native.sh       repo setup + packages + configure + migrate + admin + license
install-docker.sh       compose bundle + .env + up -d + health wait
install-<cloud>.sh      cloud variants (share install-cloud-common.sh)
upgrade.sh              → linuxpbx-ctl update   (agent: backup → swap → health → rollback)
backup.sh               → linuxpbx-ctl backup
restore.sh              rebuild from a backup archive
healthcheck.sh          → linuxpbx-ctl healthcheck
uninstall.sh            stop + remove; data PRESERVED unless --purge
linuxpbx-ctl            privileged operations CLI (update/rollback/backup/health)
agent/linuxpbxd         the privileged agent daemon (executes root-only jobs)
systemd/*.service       units for the app, the agent, and the telephony engine
docker/                 docker-compose.yml + .env.example
```

## Updates & rollback (`linuxpbx-ctl`, `linuxpbxd`)

The web UI orchestrates; the **agent (`linuxpbxd`, root) executes** — the web
app is never privileged enough to rewrite its own code. Native updates use a
Capistrano-style release layout so rollback is a symlink flip:

```
/opt/linuxpbx/releases/1.4.1/  1.4.2/
/opt/linuxpbx/current -> releases/1.4.2
/opt/linuxpbx/shared/  (.env, storage, recordings)
```

`linuxpbx-ctl update <version>` performs: preflight → verify signed manifest +
sha256 → **backup (failure aborts)** → maintenance mode (calls keep running) →
unpack → migrate → symlink flip → restart → health check → **auto-rollback if
red**. Signatures are Ed25519; the agent's update verb takes a *version
string, never a URL*, so a compromised web app cannot redirect it.

## Health check

`linuxpbx-ctl healthcheck` (a.k.a. `linuxpbx:health`) is the one probe the
installer, the agent, and monitoring all use. JSON by default; `--pretty` for
humans. Exit 0 = healthy, 1 = a critical probe failed.

## Support boundaries

Officially supported: the methods above on x86_64 (arm64: Docker + Ubuntu
native in v1.x). Everything else (Arch, NixOS, FreeBSD, LXC, …) is
community-supported via the forum.

## License

MIT — see [LICENSE](LICENSE). The LinuxPBX application and telephony engine
packages have their own licenses.
