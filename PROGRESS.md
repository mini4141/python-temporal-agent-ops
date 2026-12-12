# PROGRESS

Started: 2026-12-12. Cloud window start: not started.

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
- [ ] README.md, PROGRESS.md, docs/DECISIONS.md, docs/AI_USAGE.md, .gitignore, .gitattributes, .env.example, CI workflow

## Requirement coverage matrix (SPECS section 2)
- [ ] Python backend with Django REST Framework (`api/`)
- [ ] FastAPI services (`tools/`)
- [ ] Temporal workflows and activities (`workflows/`)
- [ ] Durable execution and retries (`workflows/tests`, crash and resume)
- [ ] Celery background tasks (`api/tasks/jobs.py`)
- [ ] PostgreSQL (`api/`)
- [ ] Change data capture (`cdc/`)
- [ ] Redis (Celery broker, cache)
- [ ] Playwright browser automation (`workflows/activities/browser.py`)
- [ ] LLM tool-calling agent (mock) (`tools/agent.py`)
- [ ] React and TypeScript console, TanStack Query (`console/`)
- [ ] Azure Container Apps, Terraform, CI/CD (`infra/`, `.github/workflows`)

## Phase 1: local (SPECS section 9)
- [ ] `tests/`: pytest, replay and activity reports
- [ ] `logs/`: crash and resume, CDC audit, Celery export, agent plan
- [ ] `screenshots/01-console.png`, `02-temporal.png`
- [ ] `scripts/test-all.sh` green, CI green on `main`

## Phase 2: cloud (SPECS section 10)
- [ ] `screenshots/01-cloud-console.png`, `02-cloud-temporal.png`
- [ ] `logs/cloud-resume.txt`, `resources.txt`

## Phase 3: destroy (SPECS section 11)
- [ ] `destroy.sh` scales container apps to 0, empties ACR, deletes the resource group
- [ ] `verify-destroyed.sh` exit 0, output in `proof/phase3-destroy/verify-destroyed.txt`

## Phase 4: write-up
- [ ] `docs/PORTFOLIO.md`
