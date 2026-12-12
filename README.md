# Python Temporal Agent Ops

[![ci](https://github.com/mini4141/python-temporal-agent-ops/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/python-temporal-agent-ops/actions/workflows/ci.yml)

Operations teams hand repetitive web tasks to AI agents, but those agents must survive failures and leave an audit trail. This platform runs each agent task as a **durable Temporal workflow**: a Django REST API stores tasks, a Python worker runs five retryable steps (mock-LLM plan through a FastAPI tool service, a Playwright browser step, summary, store, Celery notification), Postgres logical replication feeds an audit log, and a React console shows progress.

**Headline behaviour:** kill the worker after step 2, restart it, and the workflow resumes at step 3 without repeating steps 1 and 2 ([proof](proof/phase1-local/logs/crash-resume.txt)).

```mermaid
flowchart LR
  C[React console<br/>TanStack Query] -->|/api| D[Django REST API]
  D --> PG[(PostgreSQL)]
  D -->|start / signal / history| T[Temporal server]
  T --> W[Python worker]
  W -->|plan, summarise| F[FastAPI agent tools<br/>mock LLM]
  W -->|fetch_pages| PW[Playwright Chromium]
  W -->|store, notify| D
  D -->|notify, export| CE[Celery] --> RD[(Redis)]
  D -->|cache| RD
  PG -->|logical replication slot| CDC[CDC consumer] -->|audit_log| PG
```

| Part | Tech | Folder |
|---|---|---|
| Tasks, results, audit and export API | Django 5, Django REST Framework, Redis cache | `api/` |
| Background jobs | Celery (Redis broker): notification (mocked), CSV export | `api/tasks/jobs.py` |
| Agent tool service | FastAPI, Pydantic, deterministic mock LLM with tool calls | `tools/` |
| Durable workflow | Temporal Python SDK: `AgentTask`, 5 activities, retries, `cancel` signal | `workflows/` |
| Browser automation | Playwright (headless Chromium) reads a value from a test page | `workflows/activities/browser.py` |
| Change data capture | Postgres logical replication (`test_decoding`) read by a Python consumer | `cdc/` |
| Console | React, TypeScript, TanStack Query, Vite, nginx | `console/` |
| Cloud | Azure Container Apps, ACR, PostgreSQL Flexible Server, Azure Cache for Redis, Key Vault, Application Insights (Terraform) | `infra/` |

## Quickstart (local, Docker only)

```bash
bash scripts/dev-up.sh          # build and start everything, seed one task
# console http://localhost:3000, API http://localhost:8000, Temporal UI http://localhost:8088
bash scripts/test-all.sh        # every test layer plus the crash and resume demo
bash scripts/capture-proof.sh phase1-local
bash scripts/dev-down.sh
```

## Deploy and destroy (Azure)

```bash
az login
bash scripts/deploy.sh                    # terraform apply, build/push images, container apps, cloud crash demo
bash scripts/capture-proof.sh phase2-cloud
bash scripts/destroy.sh && bash scripts/verify-destroyed.sh
```

Deployment runs from a workstation; GitHub Actions only builds and tests and holds no cloud credentials.

## Proof and write-up

- [proof/README.md](proof/README.md): every artifact and what it proves
- [docs/PORTFOLIO.md](docs/PORTFOLIO.md): problem, architecture, what was hard, cost
- [docs/DECISIONS.md](docs/DECISIONS.md), [docs/AI_USAGE.md](docs/AI_USAGE.md)
