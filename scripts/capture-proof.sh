#!/usr/bin/env bash
# Capture proof for a phase: logs from real data flowing through the system, then screenshots.
#   scripts/capture-proof.sh phase1-local   (stack from dev-up.sh)
#   scripts/capture-proof.sh phase2-cloud   (endpoints from .local/cloud.env, written by deploy.sh)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PHASE="${1:?phase1-local or phase2-cloud}"
P="proof/$PHASE"
mkdir -p "$P/logs" "$P/screenshots" "$P/tests"
export MSYS_NO_PATHCONV=1
if [ "$PHASE" = "phase2-cloud" ]; then
  source .local/cloud.env   # API_URL_HOST CONSOLE_URL TEMPORAL_UI_URL TOOLS_URL_HOST
  shot() { docker run --rm -v "$(winpath "$ROOT/$P"):/out" -w /app tao/worker:local python scripts/capture.py "$@"; }
  SHOT_CONSOLE="$CONSOLE_URL"; SHOT_TEMPORAL="$TEMPORAL_UI_URL"; N=cloud-
else
  TOOLS_URL_HOST=http://localhost:8001
  shot() { docker compose run --rm --no-deps -T -v "$(winpath "$ROOT/$P"):/out" worker python scripts/capture.py "$@"; }
  SHOT_CONSOLE=http://console; SHOT_TEMPORAL=http://temporal-ui:8080; N=
fi
api() { curl -sf "$API_URL_HOST$1"; }
pretty() { python -m json.tool; }

echo "== agent plan (mock LLM, tool-calling shape)"
{
  echo "\$ POST $TOOLS_URL_HOST/plan  {title: 'check 3 items', items: [item-01, item-02, item-20]}"
  curl -sf -X POST "$TOOLS_URL_HOST/plan" -H 'Content-Type: application/json' \
    -d '{"title":"check 3 items","items":["item-01","item-02","item-20"]}' | pretty
  echo; echo "\$ same request again (deterministic: identical tool call ids)"
  curl -sf -X POST "$TOOLS_URL_HOST/plan" -H 'Content-Type: application/json' \
    -d '{"title":"check 3 items","items":["item-01","item-02","item-20"]}' | jget '["message"]["tool_calls"][0]["id"]'
  echo; echo "\$ POST $TOOLS_URL_HOST/tool/summarise"
  curl -sf -X POST "$TOOLS_URL_HOST/tool/summarise" -H 'Content-Type: application/json' \
    -d '{"statuses":{"item-01":"ok","item-02":"degraded","item-20":"down"}}' | pretty
} > "$P/logs/agent-plan.txt"

# the crash demo task is the newest finished task
TASK="$(api /tasks | python -c "import json,sys; print([t for t in json.load(sys.stdin) if t['title'].startswith('Crash demo') and t['status']=='done'][0]['id'])")"
WF="agent-task-$TASK"
echo "== task $TASK ($WF): history, CDC audit"
api "/tasks/$TASK/history" | pretty > "$P/logs/temporal-history.json"
{
  echo "Audit rows for task $TASK, written by the CDC consumer from the logical replication slot (not by the API):"
  api "/tasks/$TASK/audit" | python -c "
import json,sys
for a in json.load(sys.stdin):
    print(f\"  audit #{a['id']:<4} {a['op']:<7} lsn={a['lsn']:<12} status={a['row'].get('status')}\")"
  echo; echo "Update the task now and watch a new audit row appear:"
  before="$(api "/tasks/$TASK/audit" | jget '.__len__()')"
  curl -sf -X PATCH "$API_URL_HOST/tasks/$TASK" -H 'Content-Type: application/json' -d '{"status":"done","summary":"reviewed by operator"}' >/dev/null
  sleep 3
  after="$(api "/tasks/$TASK/audit" | jget '.__len__()')"
  echo "  audit rows before=$before after=$after"
  api "/tasks/$TASK/audit" | python -c "import json,sys; a=json.load(sys.stdin)[-1]; print('  newest:', json.dumps(a))"
  [ "$after" -gt "$before" ] && echo "PASS  a task update created an audit row"
} > "$P/logs/cdc-audit.txt"

echo "== Celery export"
{
  echo "\$ POST /exports  (queues tasks.jobs.build_export on Celery via Redis)"
  resp="$(curl -sf -X POST "$API_URL_HOST/exports")"; echo "$resp"
  EXP="$(echo "$resp" | jget '["id"]')"
  for _ in $(seq 1 30); do [ "$(api "/exports/$EXP" | jget '["status"]')" = "ready" ] && break; sleep 1; done
  echo; echo "\$ GET /exports/$EXP"; api "/exports/$EXP"; echo
  echo; echo "\$ GET /exports/$EXP?download=1  (CSV)"
  curl -sfD - "$API_URL_HOST/exports/$EXP?download=1" | tr -d '\r' | grep -iE '^(content-type|content-disposition)|,' | head -12
} > "$P/logs/celery-export.txt" 2>&1

if [ "$PHASE" = "phase1-local" ]; then
  echo "== local logs"
  docker compose exec -T api python manage.py showmigrations tasks > "$P/logs/migrate.txt"
  docker compose exec -T postgres psql -U agentops -d agentops -c '\dt' \
    -c "select slot_name, plugin, slot_type, active from pg_replication_slots" >> "$P/logs/migrate.txt"
  cp "$P/tests/e2e-crash-resume.txt" "$P/logs/crash-resume.txt"
  cp "$P/tests/pytest-api.txt" "$P/logs/pytest-api.txt"
  cp "$P/tests/pytest-tools.txt" "$P/logs/pytest-tools.txt"
  { cat "$P/tests/pytest-workflows.txt"; echo; echo "Browser activity results in the crash demo task (read by headless Chromium):";
    api "/tasks/$TASK" | python -c "import json,sys; r=[x for x in json.load(sys.stdin)['results'] if x['step']=='fetch'][0]; print(json.dumps(r, indent=1))"; } > "$P/logs/playwright-activity.txt"
  docker compose logs --no-log-prefix celery | { grep -E 'notification sent|export built' || true; } | tail -6 >> "$P/logs/celery-export.txt"
  docker compose logs --no-log-prefix cdc | tail -8 > "$P/logs/cdc-consumer.txt"
fi

echo "== screenshots"
shot console "$SHOT_CONSOLE/" "/out/screenshots/01-${N}console.png" "Crash demo"
shot temporal "$SHOT_TEMPORAL" "/out/screenshots/02-${N}temporal.png" "$WF"
CR="$P/logs/${N}crash-resume.txt"; [ "$PHASE" = "phase1-local" ] && CR="$P/logs/crash-resume.txt"
shot text "/out/logs/$(basename "$CR")" "/out/screenshots/03-${N}crash-resume.png" "Worker killed after step 2, restarted: steps 1-2 not repeated"
shot text /out/logs/cdc-audit.txt "/out/screenshots/04-${N}cdc-audit.png" "Change data capture: logical replication slot -> audit_log"
shot text /out/logs/celery-export.txt "/out/screenshots/05-${N}celery-export.png" "Celery export (Redis broker) and CSV download"
ls -1 "$P/screenshots"
