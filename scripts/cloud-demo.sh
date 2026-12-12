#!/usr/bin/env bash
# Cloud proof: crash and resume on Azure Container Apps (worker revision deactivated after step 2, then
# activated again), resource list, App Insights telemetry, then the shared proof capture.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
source .local/cloud.env
P=proof/phase2-cloud
mkdir -p "$P/logs" "$P/tests"
REV="$(az containerapp revision list --subscription "$SUB" -g "$RG" -n worker --query "[?properties.active].name | [0]" -o tsv | tr -d '\r')"
KILL="az containerapp revision deactivate --subscription $SUB -g $RG -n worker --revision $REV -o none"
START="az containerapp revision activate --subscription $SUB -g $RG -n worker --revision $REV -o none"

echo "== crash and resume against the cloud Temporal (worker revision $REV)"
BASH_EXE="$(winpath "$BASH")" python scripts/crash_resume.py "$API_URL_HOST" "$KILL" "$START" 2>&1 | redact | tee "$P/logs/cloud-crash-resume.txt"
cp "$P/logs/cloud-crash-resume.txt" "$P/logs/cloud-resume.txt"
cp "$P/logs/cloud-crash-resume.txt" "$P/tests/e2e-cloud-crash-resume.txt"

echo "== smoke tests against the cloud endpoints"
{
  for u in "$CONSOLE_URL/healthz" "$API_URL_HOST/healthz" "$TOOLS_URL_HOST/healthz" "$TEMPORAL_UI_URL/"; do
    code="$(curl -s -o /dev/null -w '%{http_code}' "$u")"
    [ "$code" = 200 ] && echo "PASS  $code $u" || { echo "FAIL  $code $u"; }
  done
} | tee "$P/tests/smoke.txt"

echo "== resources"
{
  echo "# terraform outputs"; tf output
  echo; echo "# az resource list -g $RG"
  az resource list --subscription "$SUB" -g "$RG" --query "[].{type:type, name:name, location:location}" -o table
  echo; echo "# container apps"
  az containerapp list --subscription "$SUB" -g "$RG" \
    --query "[].{name:name, state:properties.runningStatus, image:properties.template.containers[0].image, cpu:properties.template.containers[0].resources.cpu, min:properties.template.scale.minReplicas, ingress:properties.configuration.ingress.external}" -o table
  echo; echo "# postgres"
  az postgres flexible-server show --subscription "$SUB" -g "$RG" -n "$(out postgres_fqdn | cut -d. -f1)" \
    --query "{sku:sku.name, version:version, publicAccess:network.publicNetworkAccess, state:state}" -o table
  az postgres flexible-server parameter show --subscription "$SUB" -g "$RG" -s "$(out postgres_fqdn | cut -d. -f1)" -n wal_level --query "{name:name, value:value}" -o table
  echo; echo "# redis"
  az redis show --subscription "$SUB" -g "$RG" -n "$(out redis_host | cut -d. -f1)" \
    --query "{sku:sku.name, capacity:sku.capacity, publicAccess:publicNetworkAccess, tls:minimumTlsVersion}" -o table
  echo; echo "# key vault secrets (names only; apps read them through their managed identity)"
  az keyvault secret list --subscription "$SUB" --vault-name "$(out key_vault)" --query "[].name" -o tsv
} 2>&1 | redact > "$P/resources.txt"

# App Insights query as a plain table (the CLI's table output does not render analytics results)
aiq() {
  az monitor app-insights query --subscription "$SUB" -g "$RG" --app "$(out app_insights)" --analytics-query "$1" -o json |
    python -c "
import json, sys
t = json.load(sys.stdin)['tables'][0]
cols = [c['name'] for c in t['columns']]
rows = [[str(v)[:110] for v in r] for r in t['rows']]
w = [max([len(c)] + [len(r[i]) for r in rows]) for i, c in enumerate(cols)]
for r in [cols, ['-' * x for x in w]] + rows:
    print('  '.join(v.ljust(w[i]) for i, v in enumerate(r)))"
}

echo "== application insights (wait for ingestion)"
sleep 90
{
  echo "# requests and traces per service, last hour (az monitor app-insights query)"
  aiq "union requests, traces, dependencies | where timestamp > ago(1h) | summarize count() by itemType, cloud_RoleName | order by cloud_RoleName"
  echo; echo "# latest Celery and CDC log lines in App Insights"
  aiq "traces | where message has_any ('audit row written', 'export built', 'notification sent', 'worker started') | top 8 by timestamp | project timestamp, cloud_RoleName, message"
} 2>&1 | redact > "$P/logs/app-insights.txt"
cat "$P/logs/app-insights.txt" | head -30

bash scripts/capture-proof.sh phase2-cloud
for f in agent-plan cdc-audit celery-export; do mv -f "$P/logs/$f.txt" "$P/logs/cloud-$f.txt"; done
redact < "$P/logs/temporal-history.json" > "$P/logs/cloud-temporal-history.json" && rm -f "$P/logs/temporal-history.json"
MSYS_NO_PATHCONV=1 docker run --rm -v "$(winpath "$ROOT/$P"):/out" -w /app tao/worker:local python scripts/capture.py text \
  /out/logs/app-insights.txt /out/screenshots/06-cloud-app-insights.png "Application Insights: telemetry from the container apps"
MSYS_NO_PATHCONV=1 docker run --rm -v "$(winpath "$ROOT/$P"):/out" -w /app tao/worker:local python scripts/capture.py text \
  /out/resources.txt /out/screenshots/07-cloud-resources.png "Azure resources (rg-python-temporal-agent-ops)"
