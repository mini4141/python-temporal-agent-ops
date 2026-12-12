#!/usr/bin/env bash
# Start the whole stack locally (Docker Compose) and load demo data.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
docker compose up -d --build
wait_http "$API_URL_HOST/healthz"
wait_http "$CONSOLE_URL/healthz"
for _ in $(seq 1 60); do docker compose logs worker 2>/dev/null | grep -q '"worker started"' && break; sleep 2; done
docker compose logs worker | grep -q '"worker started"' || { echo "worker did not start" >&2; exit 1; }
bash scripts/seed.sh
echo "console: $CONSOLE_URL  api: $API_URL_HOST  temporal ui: $TEMPORAL_UI_URL"
