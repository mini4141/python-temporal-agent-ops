# Durable AI-agent tasks on Temporal: survive a worker crash, repeat nothing

## Problem

Operations teams want AI agents to take over repetitive web chores, such as checking the status of twenty items in an internal tool and summarising what needs attention. Agents built as one long script fail badly: a worker restart in the middle means the whole job starts again, with duplicate browser actions and duplicate notifications, and nobody can tell afterwards what happened. This project runs every agent task as a **durable Temporal workflow** of five retryable steps, with a Django REST API as the system of record, an audit trail fed by Postgres change data capture, and a React console for operators.

**Headline result:** a five-step workflow is started, the worker is killed after step 2 and restarted, and the workflow finishes from step 3. Steps 1 and 2 never run again. This was shown on Docker Compose and on Azure Container Apps, where the worker was stopped by deactivating its revision.

## Architecture

```mermaid
flowchart LR
  subgraph Azure Container Apps environment (VNet)
    C[console<br/>React + TanStack Query<br/>nginx] -->|/api| D[api<br/>Django REST Framework]
    D -->|start, signal, history| T[temporal<br/>self-hosted server, TCP ingress]
    UI[temporal-ui] --> T
    T --> W[worker<br/>Temporal Python SDK + Playwright]
    W -->|plan, summarise| F[tools<br/>FastAPI + mock LLM]
    W -->|fetch_pages: headless Chromium| F
    W -->|store, notify| D
    D --> CE[celery]
    CDC[cdc consumer]
  end
  D --> PG[(PostgreSQL Flexible Server<br/>private, wal_level=logical)]
  T --> PG
  PG -->|logical replication slot| CDC -->|audit_log| PG
  CE --> RD[(Azure Cache for Redis<br/>private endpoint, TLS)]
  D -->|cache| RD
  KV[Key Vault] -.secrets via managed identity.-> D & CE & CDC & W & T
  D & F & W & CDC -.OpenTelemetry.-> AI[Application Insights]
```

The workflow `AgentTask` runs five activities: **plan** (the FastAPI tool service returns tool calls in the usual function-calling shape from a deterministic mock model), **fetch_pages** (Playwright opens each item's page and reads its status), **summarise** (tool call), **store** (writes the result through the Django API) and **notify** (the API queues a Celery job). Each activity records its output, attempt number and worker identity through the API. Every change to the `task` row then flows through a Postgres logical replication slot into `audit_log`. Operators can stop a task with the `cancel` signal.

## Stack mapped to requirements

| Requirement | How it is met | Proof |
|---|---|---|
| Python backend, Django REST Framework | Tasks, results, audit, exports API (`api/`) | [pytest-api](../proof/phase1-local/logs/pytest-api.txt) |
| FastAPI, Pydantic | Agent tool service: `/plan`, `/tool/{name}`, test pages (`tools/`) | [agent plan](../proof/phase2-cloud/logs/cloud-agent-plan.txt) |
| Temporal workflows, activities, retries, signals | `AgentTask`, retry policy with backoff, heartbeat timeout, `cancel` signal, time-skipping and replay tests | [Temporal UI](../proof/phase2-cloud/screenshots/02-cloud-temporal.png) |
| Durable execution | Crash and resume on Compose and on Azure, 4 PASS checks each | [cloud run](../proof/phase2-cloud/logs/cloud-resume.txt) |
| Celery, Redis | Notification (mocked) and CSV export over Redis; Redis also caches the task list | [export](../proof/phase2-cloud/logs/cloud-celery-export.txt) |
| PostgreSQL, change data capture | Logical replication slot (`test_decoding`) read by a Python consumer, no Debezium | [CDC audit](../proof/phase2-cloud/screenshots/04-cloud-cdc-audit.png) |
| Playwright | One browser activity in the worker, plus its own test | [activity](../proof/phase1-local/logs/playwright-activity.txt) |
| LLM tool calling (mocked) | Deterministic model: the same input gives the same tool call ids | [plan](../proof/phase1-local/logs/agent-plan.txt) |
| React, TypeScript, TanStack Query | Console with live polling, step dots, audit trail, export download | [console](../proof/phase2-cloud/screenshots/01-cloud-console.png) |
| Azure Container Apps, ACR, Postgres Flexible Server, Azure Cache for Redis, Key Vault, Application Insights, Terraform | `infra/` (two applies: platform, then apps) | [resources](../proof/phase2-cloud/resources.txt), [App Insights](../proof/phase2-cloud/screenshots/06-cloud-app-insights.png) |
| Docker, GitHub Actions | Everything builds and tests in containers; CI runs lint, all test layers and the e2e crash demo | [CI](https://github.com/mini4141/python-temporal-agent-ops/actions) |

## Screenshots

| | |
|---|---|
| ![Console on Azure](../proof/phase2-cloud/screenshots/01-cloud-console.png) | ![Temporal UI on Azure](../proof/phase2-cloud/screenshots/02-cloud-temporal.png) |
| ![Crash and resume](../proof/phase2-cloud/screenshots/03-cloud-crash-resume.png) | ![CDC audit](../proof/phase2-cloud/screenshots/04-cloud-cdc-audit.png) |

## What was hard

- **Making "not repeated" visible.** The Temporal history shows it, but the proof also needed the data to show it. Each activity records its attempt number and a per-process worker id (a restarted container can reuse pid 1 and its hostname). The demo pauses each step for a few seconds and heartbeats, so the worker can be stopped at a known point. A step that was running when the worker died is picked up again on the new worker as attempt 2 after the 15 s heartbeat timeout.
- **Self-hosting Temporal on managed Postgres.** Temporal's visibility schema creates the `btree_gin` extension, which Azure only allows after it is added to `azure.extensions`. Temporal also needs gRPC between apps, so the environment runs in a VNet and Temporal uses TCP ingress (`temporal:7233`).
- **Redis version gaps.** The newest kombu restores unacknowledged messages with `ZRANGE … BYSCORE REV`, a Redis 6.2 command. Azure Cache for Redis runs 6.0, so the Celery worker crashed in the cloud while it was fine locally on Redis 8. Pinning Celery 5.5 and kombu 5.5 fixed it.
- **Telemetry that breaks code.** The Azure Monitor OpenTelemetry distro wraps psycopg2 cursors, and the wrapper has no replication methods. The CDC app turns that one instrumentation off.
- **nginx and DNS search suffixes.** nginx's own resolver ignores search domains, so the console's proxy needs the API's internal FQDN on Container Apps. Locally it also has to re-resolve, or it keeps a dead container's IP.
- **Region capacity.** The Burstable Postgres SKU was refused in southeastasia for this subscription, so the server ran on `GP_Standard_D2ds_v4` for the short showcase window.

## Cost

The cloud window ran from 03:48 to 05:50 UTC on 2026-12-12 (about 2 hours: 25 minutes waiting for Redis to be created, and four fix-and-redeploy rounds for the issues above). Rough cost: PostgreSQL D2ds_v4 about 0.30 USD, Container Apps (8 apps, consumption) about 0.50 USD, Redis C0, private endpoint, ACR Basic, Key Vault and Log Analytics together under 0.30 USD. **Total about 1.5 USD.** Everything was destroyed afterwards, and [verify-destroyed.txt](../proof/phase3-destroy/verify-destroyed.txt) confirms it.

## How to reproduce

```bash
bash scripts/dev-up.sh && bash scripts/test-all.sh     # local, Docker only
az login
bash scripts/deploy.sh && bash scripts/cloud-demo.sh   # Azure, southeastasia
bash scripts/destroy.sh && bash scripts/verify-destroyed.sh
```
