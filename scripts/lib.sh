#!/usr/bin/env bash
# Shared helpers. Source from other scripts.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT
cd "$ROOT"
[ -f .env ] || cp .env.example .env
export COMPOSE_PROJECT_NAME=tao
# Endpoints (local defaults; the cloud run exports its own)
API_URL_HOST="${API_URL_HOST:-http://localhost:8000}"
CONSOLE_URL="${CONSOLE_URL:-http://localhost:3000}"
TEMPORAL_UI_URL="${TEMPORAL_UI_URL:-http://localhost:8088}"
export API_URL_HOST CONSOLE_URL TEMPORAL_UI_URL

wait_http() { # url, tries (2 s apart)
  for _ in $(seq 1 "${2:-150}"); do curl -sf -o /dev/null "$1" && return 0; sleep 2; done
  echo "timeout waiting for $1" >&2; return 1
}
# Path for a Windows tool (docker bind mounts) when running under Git Bash.
winpath() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
# JSON field from stdin: jget '["id"]'
jget() { python -c "import json,sys; d=json.load(sys.stdin); print(d$1)"; }
