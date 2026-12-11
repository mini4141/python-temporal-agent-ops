# SPECS.md: Python Temporal Agent Ops

## 1. Summary

An internal agent operations tool. Operators create a task ("collect the status of 20 items"), Django stores it and starts a Temporal workflow. Activities call the FastAPI tool service (mock LLM plan, tool calls), run a Playwright browser step and write results back. Celery sends a notification and builds an export. A React console shows tasks, step status and the audit trail.

**Demo story:**
1. Start the stack and open the console.
2. Create a task; watch the Temporal workflow run five steps.
3. Kill the worker after step 2 and restart it.
4. Show the workflow resuming at step 3 in the Temporal UI.
5. Show the audit rows written from the replication stream.
6. Download the export built by Celery.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| Python backend with Django REST Framework | `api/` | `logs/pytest-api.txt` |
| FastAPI services | `tools/` | `logs/pytest-tools.txt` |
| Temporal workflows and activities | `workflows/` | `screenshots/02-temporal.png` |
| Durable execution and retries | `workflows/tests` | `logs/crash-resume.txt` |
| Celery background tasks | `api/tasks` | `logs/celery-export.txt` |
| PostgreSQL | `api/` | `logs/migrate.txt` |
| Change data capture | `cdc/` | `logs/cdc-audit.txt` |
| Redis | Celery broker, cache | `logs/pytest-api.txt` |
| Playwright browser automation | `workflows/activities/browser.py` | `logs/playwright-activity.txt` |
| LLM tool-calling agent (mock) | `tools/agent.py` | `logs/agent-plan.txt` |
| React and TypeScript console, TanStack Query | `console/` | `screenshots/01-console.png` |
| Azure Container Apps, Terraform, CI/CD | `infra/`, `.github/workflows` | `phase2-cloud/resources.txt` |

Mapped jobs (internal, kept out of the repo): 20, 21, 28. Headline items: Python, Django REST Framework, FastAPI, Temporal, Celery, PostgreSQL, Playwright, React.

## 3. Architecture

```mermaid
flowchart LR
  C[React console] --> D[Django REST API]
  D --> PG[(PostgreSQL)]
  D -->|start| T[Temporal server]
  T --> W[Python worker]
  W --> F[FastAPI agent tools]
  W --> PW[Playwright activity]
  D --> CE[Celery] --> RD[(Redis)]
  PG -->|logical replication| CDC[CDC consumer] --> PG
```

## 4. Repository layout

```
api/         Django project (tasks, audit)
tools/       FastAPI agent tool service
workflows/   Temporal workflows, activities, worker
cdc/         replication consumer
console/     React and TypeScript
infra/       Terraform
scripts/  docs/  tests/  proof/
```

## 5. Features (end-to-end)

### F1: Tasks API
- DRF endpoints to create and list tasks; creation starts a Temporal workflow.
- **Accept:** a created task has a workflow id.

### F2: Durable workflow
- Five activities: plan (FastAPI), fetch (Playwright), summarise (FastAPI), store (Django), notify (Celery).
- Retries with backoff; one signal to cancel.
- **Accept:** killing the worker after step 2 and restarting finishes the workflow without re-running steps 1 and 2.

### F3: Agent tool service
- FastAPI `POST /plan` and `POST /tool/{name}` with a deterministic mock model.
- **Accept:** the plan returns the same tool calls for the same input.

### F4: Audit by CDC
- A logical replication consumer writes `audit_log` rows for task changes.
- **Accept:** a task update creates an audit row.

### F5: Console and export
- React console lists tasks with step status; Celery builds a CSV export.
- **Accept:** the console shows the finished task and the export downloads.

## 6. Data model

- `task(id, title, status, workflow_id, created_at)`
- `result(task_id, step, output, at)`
- `audit_log(id, table, op, row, at)`

## 7. Interfaces

- **REST (Django):** `/tasks`, `/tasks/{id}`, `/exports`
- **REST (FastAPI):** `/plan`, `/tool/{name}`, `/healthz`
- **Temporal:** workflow `AgentTask`, signal `cancel`

## 8. Test plan

| Layer | Test |
|---|---|
| Unit | pytest for Django and FastAPI |
| Workflow | Temporal replay and time-skipping tests; crash and resume script |
| Activity | Playwright test page check |
| Front end | component test of the task list |

## 9. Phase 1: Local

Docker Compose runs PostgreSQL (logical replication on), Redis, Temporal (auto-setup image with UI), the Django API, the FastAPI service, the worker, the Celery worker and the React console. Local stand-ins: Compose services for Container Apps.

- [ ] `tests/`: pytest, replay and activity reports
- [ ] `logs/`: crash and resume, CDC audit, Celery export, agent plan
- [ ] `screenshots/01-console.png`, `02-temporal.png`

## 10. Phase 2: Cloud (Azure)

| Local | Azure |
|---|---|
| Compose services | Azure Container Apps (scale to zero) |
| PostgreSQL | Azure Database for PostgreSQL Flexible Server |
| Redis | Azure Cache for Redis Basic |
| local registry | ACR |
| stdout logs | Application Insights |

`scripts/deploy.sh`:
1. `terraform apply` creates the group, ACR, Container Apps environment, Postgres, Redis and Key Vault.
2. Build and push images; create the container apps.
3. Run migrations and seed.
4. Run the crash and resume script against the cloud Temporal and capture the history.

- [ ] `screenshots/01-cloud-console.png`, `02-cloud-temporal.png`
- [ ] `logs/cloud-resume.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` scales container apps to 0 and empties ACR, then deletes the resource group. `verify-destroyed.sh` checks for no Container Apps, Postgres, Redis or ACR.

## 12. Out of scope

No real LLM provider, no model training, no user management, no multi-region.
