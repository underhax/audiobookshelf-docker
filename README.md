# Hardened Audiobookshelf

[![CI](https://github.com/underhax/audiobookshelf-docker/actions/workflows/ci.yml/badge.svg)](https://github.com/underhax/audiobookshelf-docker/actions/workflows/ci.yml)
[![GitHub last commit](https://img.shields.io/github/last-commit/underhax/audiobookshelf-docker)](https://github.com/underhax/audiobookshelf-docker/commits/main)
[![GitHub issues](https://img.shields.io/github/issues/underhax/audiobookshelf-docker)](https://github.com/underhax/audiobookshelf-docker/issues)
[![GitHub repo size](https://img.shields.io/github/repo-size/underhax/audiobookshelf-docker)](https://github.com/underhax/audiobookshelf-docker)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

Minimal `FROM scratch` multi-arch (`linux/amd64`, `linux/arm64`) container image for [Audiobookshelf](https://github.com/audiobookshelf/audiobookshelf) v3.

## Differences from the Official Image

- Minimal scratch image without a shell, package manager, or system utilities, containing only the Node.js runtime, Audiobookshelf, FFmpeg, required shared libraries, CA certificates, and a static health probe.
- Strips unused server sources, build artifacts, and timezone databases (relying on the host localtime mount), with normalized root ownership, no SUID/SGID bits, and read-only file permissions.
- Runs on a read-only root filesystem with all Linux capabilities dropped, privilege escalation disabled, isolated IPC, Docker init instead of tini, and temporary filesystems for runtime caches.
- Works under any unprivileged numeric UID and GID without system user files inside the image, enforcing host-level access control on persistent volumes.
- Locks internal runtime settings and binary paths inside the image so runtime binary downloads are disabled and configuration cannot be accidentally overridden via environment files.
- Replaces shell-based wget healthchecks with a dedicated static Go probe binary.
- Exposes no host ports and communicates with a reverse proxy exclusively through the external frontend gateway network.

## Quick Start

If deploying behind [Angie Reverse Proxy](https://github.com/webstudiobond/angie-docker-compose), use its `data/conf.d/domains/audiobookshelf.conf` config (the stack creates `frontend_gateway` automatically). Otherwise, create the shared network manually:

```bash
docker network create --subnet=172.20.0.0/16 frontend_gateway
```

1. Create an unprivileged system user and directories:

```bash
APP_UID=<CHOSEN_UID>
sudo useradd -M -d /home/audiobookshelf -s /usr/sbin/nologin -u ${APP_UID} -U audiobookshelf

sudo mkdir -p /home/audiobookshelf/data/{config,metadata,audiobooks}
sudo chown root:audiobookshelf /home/audiobookshelf
sudo chmod 0750 /home/audiobookshelf
sudo chown -R audiobookshelf:audiobookshelf /home/audiobookshelf/data
sudo chmod 0700 /home/audiobookshelf/data /home/audiobookshelf/data/{config,metadata,audiobooks}
```

2. Download manifests and configure `.env`:

```bash
REPO="https://raw.githubusercontent.com/underhax/audiobookshelf-docker/main"

sudo curl -fsSL ${REPO}/docker-compose.yaml -o /home/audiobookshelf/docker-compose.yaml
sudo curl -fsSL ${REPO}/.env.example -o /home/audiobookshelf/.env
sudo chown root:root /home/audiobookshelf/{docker-compose.yaml,.env}
sudo chmod 0600 /home/audiobookshelf/{docker-compose.yaml,.env}

sudo sed -i "s/^APP_UID=.*/APP_UID=${APP_UID}/" /home/audiobookshelf/.env
sudo sed -i "s/^APP_GID=.*/APP_GID=${APP_UID}/" /home/audiobookshelf/.env
```

Optionally uncomment and pin `ABS_VERSION` in `/home/audiobookshelf/.env`. By default `./data/audiobooks` is mounted at `/audiobooks`; replace it or add more entries under `volumes:` in `/home/audiobookshelf/docker-compose.yaml` if using external storage.

3. Pull and start:

```bash
sudo docker compose -f /home/audiobookshelf/docker-compose.yaml pull
sudo docker compose -f /home/audiobookshelf/docker-compose.yaml up -d
```

## Custom ROUTER_BASE_PATH

Because the container runs `read_only: true`, `ROUTER_BASE_PATH` cannot be changed at runtime via `.env`. The published image keeps `.next/abs-base-path-snapshot` so a thin shell-less `scratch` image can be rebuilt locally via `Dockerfile.custom-path`: it rewrites `.next` with embedded `node`, restores `0444` permissions, and removes the snapshot.

1. Download `docker-compose.custom-path.yaml` and `Dockerfile.custom-path` (plus `.env.example` as above):

```bash
REPO="https://raw.githubusercontent.com/underhax/audiobookshelf-docker/main"

sudo curl -fsSL ${REPO}/docker-compose.custom-path.yaml -o /home/audiobookshelf/docker-compose.yaml
sudo curl -fsSL ${REPO}/Dockerfile.custom-path -o /home/audiobookshelf/Dockerfile.custom-path
sudo curl -fsSL ${REPO}/.env.example -o /home/audiobookshelf/.env

sudo chown root:root /home/audiobookshelf/{docker-compose.yaml,Dockerfile.custom-path,.env}
sudo chmod 0600 /home/audiobookshelf/{docker-compose.yaml,.env}
sudo chmod 0400 /home/audiobookshelf/Dockerfile.custom-path
```

2. Replace `ENV ROUTER_BASE_PATH="/change-custom-path"` in `/home/audiobookshelf/Dockerfile.custom-path` with your desired subpath (or `""` to serve from `/`).

3. Build and start:

```bash
sudo docker compose -f /home/audiobookshelf/docker-compose.yaml build --pull
sudo docker compose -f /home/audiobookshelf/docker-compose.yaml up -d
```

To update when a new base image is published, re-run the same `build --pull` and `up -d` commands (`Dockerfile.custom-path` does not pin a version and does not need editing on upgrades).

Update the `location` paths and the `$request_uri $log_abs_uri` map in `data/conf.d/domains/audiobookshelf.conf` from [Angie Reverse Proxy](https://github.com/webstudiobond/angie-docker-compose) to match your custom `ROUTER_BASE_PATH`.

## License & Attribution

This repository is licensed under the [MIT License](LICENSE).

Audiobookshelf is open-source software licensed under the [GNU General Public License v3.0](https://github.com/audiobookshelf/audiobookshelf/blob/master/LICENSE) and developed by the [Audiobookshelf](https://github.com/audiobookshelf/audiobookshelf) project.
