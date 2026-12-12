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
