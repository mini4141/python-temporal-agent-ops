# Proof index

## Phase 1: local (Docker Compose)

| Artifact | What it proves |
|---|---|
| [screenshots/01-console.png](phase1-local/screenshots/01-console.png) | React console (TanStack Query): tasks with 5/5 steps, per-step attempt and worker, CDC audit trail, Celery exports |
| [screenshots/02-temporal.png](phase1-local/screenshots/02-temporal.png) | Temporal UI: `AgentTask` completed; `summarise` shows retry 2 after the worker was killed |
| [screenshots/03-crash-resume.png](phase1-local/screenshots/03-crash-resume.png) | Crash and resume run rendered from the log |
| [screenshots/04-cdc-audit.png](phase1-local/screenshots/04-cdc-audit.png) | Audit rows from the logical replication slot; an update creates a new row |
| [screenshots/05-celery-export.png](phase1-local/screenshots/05-celery-export.png) | Celery export built and downloaded as CSV |
| [logs/crash-resume.txt](phase1-local/logs/crash-resume.txt) | Worker killed after step 2, restarted: steps 1-2 ran once on worker A, steps 3-5 on worker B, history schedules each activity once |
| [logs/temporal-history.json](phase1-local/logs/temporal-history.json) | Full event list of the crash demo workflow |
| [logs/cdc-audit.txt](phase1-local/logs/cdc-audit.txt), [logs/cdc-consumer.txt](phase1-local/logs/cdc-consumer.txt) | Change data capture: INSERT/UPDATE rows with LSNs, consumer log |
| [logs/celery-export.txt](phase1-local/logs/celery-export.txt) | Celery jobs over Redis: export CSV and mocked notification log lines |
| [logs/agent-plan.txt](phase1-local/logs/agent-plan.txt) | FastAPI mock LLM: tool-calling response, same ids for the same input |
| [logs/playwright-activity.txt](phase1-local/logs/playwright-activity.txt) | Playwright activity test and statuses read by Chromium in the demo |
| [logs/migrate.txt](phase1-local/logs/migrate.txt) | Django migrations on PostgreSQL, tables, logical replication slot |
| [logs/pytest-api.txt](phase1-local/logs/pytest-api.txt), [logs/pytest-tools.txt](phase1-local/logs/pytest-tools.txt) | pytest for Django (incl. Redis cache) and FastAPI |
| [tests/](phase1-local/tests/) | JUnit XML and logs: pytest API, tools/CDC, Temporal time-skipping + replay + Playwright, vitest console, e2e |

## Phase 2: Azure (Container Apps, southeastasia)

| Artifact | What it proves |
|---|---|
| [screenshots/01-cloud-console.png](phase2-cloud/screenshots/01-cloud-console.png) | Console on Container Apps (nginx proxy to the internal API): tasks, steps by worker replica, CDC audit trail |
| [screenshots/02-cloud-temporal.png](phase2-cloud/screenshots/02-cloud-temporal.png) | Self-hosted Temporal UI on Container Apps: workflow completed, `summarise` retried after the worker stopped |
| [screenshots/03-cloud-crash-resume.png](phase2-cloud/screenshots/03-cloud-crash-resume.png) | Cloud crash demo rendered from the log |
| [logs/cloud-resume.txt](phase2-cloud/logs/cloud-resume.txt) | Worker revision deactivated after step 2, activated again: steps 1-2 not repeated, 4 PASS checks |
| [logs/cloud-temporal-history.json](phase2-cloud/logs/cloud-temporal-history.json) | Event history of the cloud crash demo workflow |
| [screenshots/04-cloud-cdc-audit.png](phase2-cloud/screenshots/04-cloud-cdc-audit.png), [logs/cloud-cdc-audit.txt](phase2-cloud/logs/cloud-cdc-audit.txt) | Logical replication on Azure PostgreSQL Flexible Server (`wal_level=logical`) feeding `audit_log` |
| [screenshots/05-cloud-celery-export.png](phase2-cloud/screenshots/05-cloud-celery-export.png), [logs/cloud-celery-export.txt](phase2-cloud/logs/cloud-celery-export.txt) | Celery on Azure Cache for Redis (TLS, private endpoint) builds the CSV export |
| [logs/cloud-agent-plan.txt](phase2-cloud/logs/cloud-agent-plan.txt) | FastAPI tool service on Container Apps: mock LLM tool calls |
| [screenshots/06-cloud-app-insights.png](phase2-cloud/screenshots/06-cloud-app-insights.png), [logs/app-insights.txt](phase2-cloud/logs/app-insights.txt) | Application Insights: requests, dependencies and traces per service (api, tools, worker, cdc) |
| [screenshots/07-cloud-resources.png](phase2-cloud/screenshots/07-cloud-resources.png), [resources.txt](phase2-cloud/resources.txt) | Every deployed resource: 8 container apps, private Postgres (`publicAccess Disabled`), Redis Basic C0 (private), ACR, Key Vault secret names, Log Analytics |
| [tests/smoke.txt](phase2-cloud/tests/smoke.txt), [tests/e2e-cloud-crash-resume.txt](phase2-cloud/tests/e2e-cloud-crash-resume.txt) | Cloud smoke tests (4 endpoints 200) and the e2e run |

## Phase 3: destroy

| Artifact | What it proves |
|---|---|
| [verify-destroyed.txt](phase3-destroy/verify-destroyed.txt) | `verify-destroyed.sh` exit 0: no resource group, no container apps, Postgres, Redis, ACR, private endpoint, workspace or tagged resource left |
