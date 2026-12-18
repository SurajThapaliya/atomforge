# Skill: docker

Category: infra · Test runner: n/a (invokes each stack's own runner via `docker compose exec`)
When to use: read before writing or editing `docker-compose.yml`, any `Dockerfile`, or
anything under `docker/`; read before any atom that changes how services start, connect, or
persist data locally.

## Setup

- One `docker-compose.yml` at the repo root defines every local service by name matching its
  role (`frontend`, `backend`, `db`, plus `queue`/`cache` only if the SRS actually needs them —
  no speculative services). Compose is for **local development only**; production deployment
  topology is a separate, explicit decision (its own ADR), never assumed from Compose.
- Pin every base image to a specific version tag (`node:20-alpine`, `php:8.3-fpm`,
  `mysql:8.4`, `postgres:16`) — `latest` is a review blocker; it breaks reproducibility across machines.
- One `Dockerfile` per service that needs a custom image (frontend, backend); the database
  uses the stock image with a named volume, no custom Dockerfile.
- Multi-stage builds for any service with a build step (Next.js, Laravel's asset pipeline):
  a `deps`/`build` stage installs and compiles, a slim final stage copies only the built
  output + production dependencies. Dev-mode Compose targets an earlier stage (hot reload);
  never ship the dev-stage image.

## Secrets & Config

- MUST NOT commit `.env` (or any file with real credentials/connection strings). Commit
  `.env.example` with every required key present and a placeholder value
  (`DB_PASSWORD=changeme`), never a real one. This mirrors the org's secrets-manager
  requirement even at the local-dev layer — get the habit right here so it doesn't have to be
  relearned in the production pipeline.
- Service-to-service config (DB host/port/name, API base URL) comes from Compose environment
  variables referencing `.env`, never hardcoded in `docker-compose.yml`, a `Dockerfile`, or
  application source.
- Third-party credentials (API keys for external providers) MUST only reach the containers
  that call that provider — typically `backend`, never a browser-facing `frontend`. A
  credential in a frontend service's env block or image layers is a HIGH finding.
- Project-specific rules (which service owns which credential, required ports) belong in the
  project's `docs/guardrails/`, not in this skill.

## Networking & Data

- Services communicate over Compose's default bridge network by service name
  (`backend` reaches the DB at `db:<port>`, never a hardcoded IP or `localhost`).
- Only the `frontend` service (and `backend` if it must serve an API directly during local
  dev) publishes a host port. The database does NOT publish a host port unless a developer
  explicitly needs a local DB client — prefer `docker compose exec db <db-cli> ...` over an
  exposed port, least-privilege by default.
- Database data lives in a named volume (e.g. `db-data:/var/lib/mysql` or
  `db-data:/var/lib/postgresql/data`), never an anonymous volume
  or bind-mount of arbitrary host paths — reproducible teardown (`docker compose down -v`)
  must not silently touch unrelated host directories.
- Healthchecks on `db` (and any service another service depends on at startup); `depends_on`
  uses `condition: service_healthy`, not just start-order, so the backend never boots against
  a database that isn't ready yet.

## Testing

- Each stack's own test runner (`state.json.testRunner`) runs INSIDE its container via
  `docker compose exec <service> <command>` — e.g. `docker compose exec frontend npm test`,
  `docker compose exec backend <test command>`. Local test results must match what CI runs;
  a test that only passes on a developer's bare-metal Node/PHP install and fails in the
  container is a defect in the image, not an exception to wave through.
- `docker compose exec backend <migrate-and-seed command>` (e.g. `php artisan migrate --seed`,
  `npx prisma migrate reset`) is
  the one documented way to get a fresh local database into a known state — atoms MUST NOT
  invent ad-hoc alternate seeding paths.

## Formatting

- `docker-compose.yml` and every `Dockerfile` pass `hadolint`/`docker compose config
  --quiet` (or the project's chosen linter) before commit — applied, not debated.
