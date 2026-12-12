# Decisions

- 2026-12-12: Every build, test and screenshot runs inside containers (python:3.12-slim, the official Playwright Python image, node:22-alpine). Host Python is 3.14, so containers keep the 3.12 target and leave no host caches behind.
- 2026-12-12: Compose project and image prefix `tao` so cleanup matches exactly what this project made.
- 2026-12-12: Two Python images: `tao/app` (Django API, Celery, CDC consumer, FastAPI tools) and `tao/worker` (Temporal worker on the Playwright base image with Chromium).
- 2026-12-12: Each activity posts a result row (step, attempt, worker host and pid) to Django, so "steps 1 and 2 did not run again" is visible in data as well as in the Temporal history.
- 2026-12-12: Crash demo uses `STEP_DELAY_SECONDS` (activities heartbeat while they wait) and a 10 s heartbeat timeout, so a step that was running when the worker died is retried quickly on the new worker.
- 2026-12-12: CDC uses the built-in `test_decoding` output plugin (available on stock Postgres and Azure Flexible Server) read through psycopg2's replication protocol; no wal2json build needed.
- 2026-12-12: Exports are stored as CSV text in PostgreSQL, so the Celery container and the API container need no shared disk in Container Apps.
- 2026-12-12: The React console calls the API through its own nginx (`/api/` proxy), so there is no CORS setup and one public URL for the console.
- 2026-12-12: Screenshots are rendered by a Python Playwright script inside the worker image, so no Node or browser is installed on the host for proof.
- 2026-12-12: Console nginx re-resolves the API name (`resolver` + variable upstream); a fixed upstream kept a dead container IP after the API was recreated.
- 2026-12-12: Azure: Postgres and Redis are private (VNet-delegated Postgres, Redis private endpoint); the Container Apps environment runs in the same VNet, so Temporal gets TCP ingress (`temporal:7233`).
- 2026-12-12: Azure Postgres `require_secure_transport=off`: the server is reachable only inside the VNet and Temporal's auto-setup image connects without TLS. Redis uses TLS (6380) with the access key from Key Vault.
- 2026-12-12: Secrets live in Key Vault and reach the container apps as Key Vault references through one user-assigned identity, which also pulls from ACR (admin user off).
- 2026-12-12: Log Analytics retention is 30 days (lowest value the PerGB2018 SKU accepts, 1 day is not possible); the workspace is destroyed with the group.
- 2026-12-12: Two Terraform applies: platform first, then container apps once the images are in ACR. Temporal images are copied into ACR with `az acr import` (no Docker Hub pulls from Azure).
- 2026-12-12: The API has internal ingress only; the console's nginx is the single public entry (`/api`). The FastAPI tool service is public so the proof script can call `/plan`.
- 2026-12-12: Cloud crash demo stops the worker by deactivating its revision and starts it again by activating it.
- 2026-12-12: The CDC consumer grants itself the REPLICATION attribute at start (needed on Azure Flexible Server, a no-op for the local superuser).
