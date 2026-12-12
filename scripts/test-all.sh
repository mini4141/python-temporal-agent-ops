#!/usr/bin/env bash
# Every local test layer, all inside containers. Exits non-zero on the first failure.
#   pytest (Django API, FastAPI tools, CDC parser), Temporal time-skipping + replay, Playwright activity,
#   React component test, then the end-to-end crash and resume flow on the full stack.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
OUT="${TEST_OUT:-proof/phase1-local/tests}"
mkdir -p "$OUT"
VOL="$(winpath "$ROOT/$OUT"):/out"
export MSYS_NO_PATHCONV=1

docker compose build
docker compose up -d postgres redis tools

echo "== pytest: Django REST API (PostgreSQL, Redis cache, Celery eager)"
docker compose run --rm --no-deps -T -v "$VOL" api pytest -q -p no:cacheprovider --junitxml=/out/pytest-api.xml 2>&1 | tee "$OUT/pytest-api.txt"

echo "== pytest: FastAPI agent tools and CDC parser"
docker compose run --rm --no-deps -T -v "$VOL" -w /app api pytest -q -p no:cacheprovider tools cdc --junitxml=/out/pytest-tools.xml 2>&1 | tee "$OUT/pytest-tools.txt"

echo "== pytest: Temporal workflow (time-skipping, retry, signal, replay) and Playwright activity"
docker compose run --rm --no-deps -T -v "$VOL" worker pytest -q -p no:cacheprovider -c workflows/pytest.ini workflows/tests \
  --junitxml=/out/pytest-workflows.xml 2>&1 | tee "$OUT/pytest-workflows.txt"

echo "== vitest: React console component test"
docker build -q --target test -t tao/console-test:local console >/dev/null
docker run --rm -v "$VOL" tao/console-test:local sh -c "npm test && cp reports/console-junit.xml /out/" 2>&1 | tee "$OUT/vitest-console.txt"

echo "== e2e: full stack, crash and resume"
bash scripts/dev-up.sh
STEP_DELAY_SECONDS=8 docker compose up -d worker
for _ in $(seq 1 60); do docker compose logs worker | grep -q '"step_delay_seconds": 8' && break; sleep 2; done
BASH_EXE="$(winpath "$BASH")" python scripts/crash_resume.py "$API_URL_HOST" "docker compose kill worker" \
  "docker compose rm -f worker && STEP_DELAY_SECONDS=8 docker compose up -d --no-deps worker" 2>&1 | tee "$OUT/e2e-crash-resume.txt"
docker compose up -d --no-deps worker   # back to no demo delay
echo "ALL TEST LAYERS PASSED"
