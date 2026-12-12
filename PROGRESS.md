# PROGRESS

Started: 2026-12-12. Cloud window: 2026-12-12T03:48:24Z (deploy.sh start) to 05:50Z (verify-destroyed exit 0), about 2 h; Azure southeastasia.

## Baseline (before build, 2026-12-12)
- Free space on C: 41.7 GB (41749 MB)
- `docker system df`: Images 3 (2.842 GB), Containers 3, Local volumes 10 (468.6 MB), Build cache 0
- Containers: roblox-trend-analytics-postgres-1, casebook-embeddings, casebook-vector-db
- Networks: bridge, casebook_default, host, kind, none, roblox-trend-analytics_default
- Volumes: 10 pre-existing (casebook_*, roblox-trend-analytics_*, anonymous)
- kind clusters: none
- Docker WSL disk `docker_data.vhdx`: 8.5 GB
- Caches: every build and test runs inside containers (Python, Node, Playwright), so no host package cache is used
- Project compose name / label: `tao` (images `tao/*`)

## Phase 0: scaffold
- [x] README.md, PROGRESS.md, docs/DECISIONS.md, docs/AI_USAGE.md, .gitignore, .gitattributes, .env.example, CI workflow

## Requirement coverage matrix (SPECS section 2)
- [x] Python backend with Django REST Framework (`api/`)
- [x] FastAPI services (`tools/`)
- [x] Temporal workflows and activities (`workflows/`)
- [x] Durable execution and retries (`workflows/tests`, crash and resume)
- [x] Celery background tasks (`api/tasks/jobs.py`)
- [x] PostgreSQL (`api/`)
- [x] Change data capture (`cdc/`)
- [x] Redis (Celery broker, cache)
- [x] Playwright browser automation (`workflows/activities/browser.py`)
- [x] LLM tool-calling agent (mock) (`tools/agent.py`)
- [x] React and TypeScript console, TanStack Query (`console/`)
- [x] Azure Container Apps, Terraform, CI/CD (`infra/`, `.github/workflows`)

## Phase 1: local (SPECS section 9)
- [x] `tests/`: pytest, replay and activity reports
- [x] `logs/`: crash and resume, CDC audit, Celery export, agent plan
- [x] `screenshots/01-console.png`, `02-temporal.png`
- [x] `scripts/test-all.sh` green, CI green on `main` (run 48926418937)

## Phase 2: cloud (SPECS section 10)
- [x] `screenshots/01-cloud-console.png`, `02-cloud-temporal.png`
- [x] `logs/cloud-resume.txt`, `resources.txt`

## Phase 3: destroy (SPECS section 11)
- [x] `destroy.sh` scales container apps to 0, empties ACR, deletes the resource group
- [x] `verify-destroyed.sh` exit 0, output in `proof/phase3-destroy/verify-destroyed.txt`

## Phase 4: write-up
- [x] `docs/PORTFOLIO.md`

## Phase 2 notes (fixes during the cloud run)
- Postgres `B_Standard_B1ms` SkuNotAvailable -> `GP_Standard_D2ds_v4`.
- Terraform `for_each` over apps with different object shapes -> iterate over app names.
- nginx could not resolve `api` (no search suffixes) -> internal FQDN.
- Temporal schema needs `btree_gin` -> `azure.extensions=BTREE_GIN`.
- CDC broke under OpenTelemetry psycopg2 instrumentation -> disabled for the CDC app.
- Celery crashed on Azure Redis 6.0 (kombu 5.7 uses a 6.2 command) -> Celery 5.5.3 / kombu 5.5.4 (image v3).
- Seed task 1 in the cloud stayed `created`: it was posted while Temporal was still failing its schema setup. Later tasks ran normally.
- Destroy: 41 resources, `verify-destroyed.sh` exit 0, Key Vault purged.
