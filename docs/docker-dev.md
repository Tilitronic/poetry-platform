# Dev Environment (Docker)

One dev workstation container + one stateful service container (PostgreSQL).
OpenWebUI intentionally runs per-developer (locally in WSL Docker) — not here.

## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│  dev container (poetry-dev)                                   │
│  opencode + OMO slim · Node 24 · Python 3 · pnpm · bun · mise│
│   uv · Rust (wasm32) · Playwright · crawl4ai                 │
│   /workspace = this monorepo (bind mount)                    │
│   pnpm dev  →  turbo runs author-studio (Quasar dev server)  │
│                → :9000                                       │
│   api-server (FastAPI) and publishing-platform (Nuxt) are    │
│   NOT started by turbo: api-server is Python (start it with  │
│   uvicorn), publishing-platform has no `dev` script.         │
└──────────────────────────┬───────────────────────────────────┘
                           │ compose network
┌──────────────────────────▼───────────────────────────────────┐
│  postgres container (poetry-postgres)  postgres:16-alpine    │
│  named volume `pgdata` — data survives restarts              │
│  reachable from dev as `postgres:5432`                       │
└──────────────────────────────────────────────────────────────┘
```

## Quick Start

**Prerequisite:** `make` must be installed on the host. On Debian/Ubuntu:
`sudo apt-get install make`. The container has `make` for in-container use; the
host needs it to run the Makefile targets (`make up`, `make shell`, etc.).

```bash
cp .env.example .env            # configure ports / postgres creds
# optionally drop API keys into secrets/ (see secrets/README.md)
make up                         # build dev image + start postgres + dev
make shell                      # shell into the workstation container
make install                    # pnpm install (first time / after dep changes)
make dev                        # start author-studio only (turbo run dev)
```

`make dev` starts **author-studio** only — it is the only app with a `dev`
script. Start the others manually inside the container:

```bash
# api-server (Python/FastAPI) — NOT started by turbo
docker compose exec dev bash -c 'cd /workspace/apps/api-server && uv run uvicorn app.main:app --host 0.0.0.0 --port 8000'
# publishing-platform (Nuxt) has no `dev` script yet
```

Open in browser: `http://localhost:9000` (author-studio), `:8000` (api), `:3000` (publishing).

## Make Targets

| Target          | What it does                                                           |
| --------------- | ---------------------------------------------------------------------- |
| `make build`    | Build the dev image                                                    |
| `make up`       | Start dev + postgres in background                                     |
| `make shell`    | Open a bash shell in the dev container                                 |
| `make opencode` | Run `opencode` in the dev container                                    |
| `make dev`      | `pnpm dev` → turbo starts author-studio (only app with a `dev` script) |
| `make install`  | `pnpm install` inside the dev container                                |
| `make db-psql`  | `psql` into postgres                                                   |
| `make logs`     | Follow compose logs                                                    |
| `make down`     | Stop containers (keep data)                                            |
| `make clean`    | Stop containers + wipe volumes (ALWAYS requires `CLEAN_CONFIRM=1`)     |

## Secrets

API keys live as files in `secrets/` (git-ignored), mounted read-only into the
container at `/run/secrets`. The entrypoint loads only whitelisted names into
env. See `secrets/README.md` for the full list.

```bash
echo "sk-ant-..." > secrets/anthropic_api_key
make up   # or: docker compose up -d
```

## The `dev` container image

Built from `Dockerfile.dev` (Debian 13 slim, pinned + SHA256-verified
installers). It is intentionally **not** distroless and not read-only — dev
must write (pnpm install, WASM builds, dev-server caches). The entrypoint starts
as root only to repair the OpenCode state-dir ownership, then drops to the `dev`
user (UID/GID 1000) via gosu. A bare `docker compose exec dev bash` bypasses the
entrypoint and runs as root, so use `make opencode` / `scripts/opencode-dev` for
the self-healing drop to dev. Playwright + crawl4ai are pre-installed for
browser automation under a virtual X display (Xvfb).

## Notes

- `node_modules` lives in a named volume (`pnpm_store_v2`), not on the host —
  the host repo stays clean and the container keeps its own dependency tree.
  The `_v2` key is deliberate (ADR 17): the promoted service reuses the V2
  host volumes so authenticated state and the session DB carry over untouched.
- Client state lives in named volumes: `dev_v2_state` (`~/.local/share`: auth,
  session DB, logs), `dev_v2_cache` (`~/.cache`) and `dev_v2_config`
  (`~/.config/opencode`: the runtime-minted `service.json` credential). The
  config dir is NOT baked into the image - the runtime writes the credential on
  first use - so it needs the volume to survive a recreate.
- Postgres data lives in named volume `pgdata`.
- `make clean` runs `compose down -v`, which always destroys the postgres data,
  the V2 state/cache volumes and the V1 rollback snapshot (`pnpm_store`,
  `dev_state`, `dev_cache`, unmounted since the cutover). It therefore ALWAYS
  requires the confirmation variable: `CLEAN_CONFIRM=1 make clean`.
- To run opencode interactively inside the container: `make opencode`.
- For a full end-to-end stack in one shot (author-studio + opencode), use two
  terminals: `make dev` in one, `make opencode` in the other.

## Troubleshooting

### `lint-staged` fails with "could not write index" on commit (DIA-260821-m7vk)

- **Symptom:** committing from the dev container, the pre-commit hook
  (`lint-staged`) aborts with `could not write index` / `EACCES`, and the
  commit is blocked by the hard pre-commit gate (DIA-094).
- **Cause:** UID mismatch at the bind-mount boundary. `.git/` is owned by the
  host user, but the container's `dev` user runs as a hardcoded UID 1000. When
  your host UID != 1000, `dev` cannot write to `.git/index`. `git config
--system safe.directory` (DIA-185) bypasses git's ownership _check_ but not
  the write _permission_.
- **Fix:** align the container UID with the host UID.
  1. Run `id -u` and `id -g` on the host.
  2. Add `USER_UID=<your-uid>` and `USER_GID=<your-gid>` to `.env`
     (see `.env.example`).
  3. Rebuild the image so the `dev` user is created with your UID/GID, and the
     entrypoint migrates ownership of `.git/` + the named volumes at boot:
     `make down && make build && make up`. This is a recreate, not a wipe: it
     keeps the database and every named volume.
     **Warning:** `make clean` is NOT part of this recipe - it is only for a
     full database-and-state wipe (`down -v` with `CLEAN_CONFIRM=1`).
- **Warning:** `make clean` wipes the named volumes — including PostgreSQL data
  (`pgdata`) and the pnpm store. Back up first if you need to keep them. This
  is the only supported rollback if the permission migration goes wrong.

### Detecting whether you are inside the dev container

The canonical check is `hostname = poetry-dev` (see `scripts/in-container.sh`).
The merge-gate evidence script `scripts/check-stack-ready.sh` runs a real
postgres protocol exchange from inside the container, proving database
reachability. `docker compose ps` is not runnable from inside the dev
container: neither the container-engine CLI nor its socket is mounted into the
dev service, so it must never be prescribed for in-container verification. If
OpenCode is active, it IS already running inside the dev container, so the dev
service being up is self-evident. What needs verifying is that the database is
reachable from the container's network namespace -- exactly what
`check-stack-ready.sh` proves.

## Bring-up on a second machine (Linux, macOS, Windows + WSL2)

### Clone location

Clone inside the Linux filesystem: on WSL2 a path under `~/`, never `/mnt/c/...`.
The compose bind mount is `.:/workspace:z`, so a cross-filesystem mount also
breaks inotify and file ownership.

### Create the secret placeholders before `up`

The five file secrets are git-ignored, so a fresh clone has none and compose
fails to resolve them (populate them via `secrets/README.md`):

    mkdir -p secrets && touch secrets/anthropic_api_key secrets/openai_api_key secrets/context7_api_key secrets/github_token secrets/exa_api_key

### `.env` is optional

Every interpolation in `docker-compose.yml` has a default, so
`cp .env.example .env` is only needed to override ports or `USER_UID` / `USER_GID`.

### Container engine

Podman is the supported path, WSL2 included: `scripts/compose-env.sh` adds
`docker-compose.podman.yml` plus, on WSL2, `docker-compose.wsl.yml` (selected
from `/proc/version`, or forced with `COMPOSE_OS=wsl`).

Known limitation: Docker does not currently bring up cleanly on this branch. The
base `docker-compose.yml` carries `userns_mode: keep-id` for `dev`, which Docker
rejects, and the Docker overlay does not reset it. Tracked as an open ticket on
Docker host parity.

### Minimum sequence

    bash scripts/container-engine.sh compose up -d
    bash scripts/container-engine.sh compose exec -T dev pnpm install
    bash scripts/container-engine.sh compose exec --user dev dev bash

One workstation service (`dev`), one stateful service (`postgres`); there is no
profile to select any more (ADR 17).

**Switchover (once, on the host):** the canonical host ports 9000/8000/3000 are
shared, so the old container must be gone before the promoted service starts.
`compose down` alone does NOT do that: once the parallel service is removed from
`docker-compose.yml`, compose no longer knows it and `poetry-dev-v2` becomes an
orphan that keeps running. Remove BOTH old containers explicitly, then start:

    # strong recommendation: take a postgres dump first (see docs/dev-infra)
    bash scripts/container-engine.sh compose down   # stops the services still in the file
    podman rm -f --ignore poetry-dev poetry-dev-v2  # docker: docker rm -f poetry-dev poetry-dev-v2
    bash scripts/container-engine.sh compose up -d --build

Never start the new container while an old one is still up: two containers
mounting `dev_v2_state` / `dev_v2_cache` at once would run two OpenCode
processes against the same SQLite session database and cache tree.

What carries over: `/home/dev/.local/share` (authenticated state, session DB,
logs) and `/home/dev/.cache` (OMO package cache, model cache) are the existing
V2 volumes, so they carry over by key. `/home/dev/.config/opencode` is a NEW
volume (`dev_v2_config`): it starts empty, so the runtime mints a fresh client
credential (`service.json`) on first boot - from then on that credential
survives every recreate. What does NOT carry over: `/home/dev/.local/state`
(runtime service registration, TUI tab state and prompt history); it is
container-local and regenerated on boot, so shell prompt history does not
survive the switchover. `node_modules` lives in `pnpm_store_v2`; run
`make install` if the store needs a refresh.

### WSL2 specifics

- Docker Desktop integration must be enabled for THIS distro, not only the default one.
- Docker auto-start inside WSL2 Ubuntu is a known failure; start the engine by hand.
- Memory/CPU caps on the WSL VM cause vsock/disconnect stalls; leave headroom.
