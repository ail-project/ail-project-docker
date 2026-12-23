# AIL Framework with Docker Compose

Run a single [AIL Framework](https://github.com/ail-project/ail-framework) instance with its web interface, API and processing workers. This setup targets a fresh installation on a trusted host.

## Start AIL

Use Docker Engine with BuildKit and Docker Compose v2.20 or newer. Plan for at least 16 GiB of RAM and 4 CPUs on Linux. The full set of workers used about 12 GiB while idle in testing. Leave extra memory and disk space for data and analysis jobs. The first build needs internet access for the framework, submodules, browser assets and Python packages, including CPU PyTorch. Allow several minutes for the build and worker startup.

```sh
git clone https://github.com/ail-project/ail-project-docker.git
cd ail-project-docker
docker compose up --build --wait --wait-timeout 420
docker compose exec web cat /var/lib/ail/DEFAULT_PASSWORD
```

Open [https://localhost:7000/login](https://localhost:7000/login). The certificate is self-signed and unique to this installation. To use another local port, set `AIL_PORT=7443` in a file named `.env` before first startup. The initial port also sets the notification URL in `core.cfg`.

The last command shows the generated admin email, password and API key. Keep them private and change the password at first login. AIL removes the file when you change the password. Starting the stack again preserves existing accounts.

Only the web port is published, on IPv4 loopback. For a remote Docker host, use an SSH tunnel, for example `ssh -L 7000:127.0.0.1:7000 user@host`. Review your TLS, access controls and outbound network policy before making AIL available to others.

## Services

| Service | Purpose |
| --- | --- |
| `configure` | Creates the initial AIL and Kvrocks configuration, random namespace passwords and local TLS certificate. |
| `kvrocks` | Stores users, metadata and object relationships. |
| `cache`, `logs`, `queues` | Separate Redis instances for cache, live log and submission status, and persistent work queues. |
| `web` | Checks the databases, creates an admin only if there are no users, then serves HTTPS using one threaded Gunicorn worker. AIL generates a session signing key per process. |
| `workers` | Initializes the queue graph and runs background processes under Supervisor. The worker list comes from the pinned framework launcher. |

The `configure` container exits after setup. Workers start when the web login page is available. The databases are on an internal network. Web and worker containers can reach external services. Optional infrastructure such as Lacus, Meilisearch and Pystemon is outside this stack. To enable the optional translation worker, set `libretranslate` in the `[Translation]` section of `/var/lib/ail/core.cfg` and restart web and workers. Some features, including OCR, may download models on first use.

## Operate and back up

```sh
docker compose ps -a
docker compose logs --tail=100 web workers
docker compose exec workers supervisorctl -c /tmp/supervisord.conf status
docker compose down
docker compose up --wait --wait-timeout 420
```

Keep the Compose project name stable because it determines the volume names. For a consistent backup, stop the stack with `docker compose down` and back up all four named volumes together.

- `ail-data` contains submitted files, custom rules, logs, TLS material and `/var/lib/ail/core.cfg`.
- `kv-data` contains the Kvrocks database. Keep `kv-config` with it and with `ail-data` so namespace passwords stay in sync.
- `queue-data` contains Redis append-only files for queued work.

Protect backups as sensitive data. **Adding `--volumes` to `docker compose down` permanently deletes the deployment data.** Cache and live log Redis data are temporary.

The Dockerfile pins the framework commit. Review upstream migrations and configuration changes before moving to another revision. Rebuild images for code changes. This stack does not perform in-place framework upgrades.

## Smoke test

Run `sh tests/smoke.sh` to build an isolated Compose project on port 17000, submit a test item through the authenticated API and check storage, identity and credentials across container recreation. The test removes its own volumes on exit.
