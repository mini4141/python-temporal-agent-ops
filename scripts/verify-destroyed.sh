#!/usr/bin/env bash
# Exits non-zero if anything billable from this project is still in the subscription.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
fail=0
if [ "$(az group exists -n "$RG" --subscription "$SUB")" = "true" ]; then echo "FAIL resource group $RG still exists"; fail=1; else echo "ok   resource group $RG does not exist"; fi
for type in "Microsoft.App/containerApps:Container App" "Microsoft.App/managedEnvironments:Container Apps environment" \
            "Microsoft.DBforPostgreSQL/flexibleServers:PostgreSQL Flexible Server" "Microsoft.Cache/Redis:Azure Cache for Redis" \
            "Microsoft.ContainerRegistry/registries:Container Registry" "Microsoft.Network/privateEndpoints:Private endpoint" \
            "Microsoft.OperationalInsights/workspaces:Log Analytics workspace"; do
  rt="${type%%:*}"; label="${type##*:}"
  ids="$(az resource list --subscription "$SUB" --resource-type "$rt" --query "[?tags.Project=='$TAG_PROJECT' || contains(id, '$RG')].id" -o tsv 2>/dev/null | tr -d '\r')"
  live=""
  for id in $ids; do az resource show --ids "$id" >/dev/null 2>&1 && live="$live $id"; done   # tag index can lag: confirm with a direct call
  if [ -n "$live" ]; then echo "FAIL $label still present:$live"; fail=1; else echo "ok   no $label for $TAG_PROJECT"; fi
done
left="$(az resource list --subscription "$SUB" --tag "Project=$TAG_PROJECT" --query '[].id' -o tsv 2>/dev/null | tr -d '\r' | while read -r id; do [ -n "$id" ] && az resource show --ids "$id" >/dev/null 2>&1 && echo "$id"; done)"
if [ -n "$left" ]; then echo "FAIL tagged resources remain: $left"; fail=1; else echo "ok   no resource tagged Project=$TAG_PROJECT"; fi
# Container Apps creates a managed resource group (ME_cae-tao_...) that must go with the environment
mrg="$(az group list --subscription "$SUB" --query "[?starts_with(name, 'ME_cae-tao')].name" -o tsv 2>/dev/null | tr -d '\r')"
if [ -n "$mrg" ]; then echo "FAIL managed resource group remains: $mrg"; fail=1; else echo "ok   no Container Apps managed resource group"; fi
dkv="$(az keyvault list-deleted --subscription "$SUB" --query "[?properties.tags.Project=='$TAG_PROJECT'].name" -o tsv 2>/dev/null | tr -d '\r')"
if [ -n "$dkv" ]; then echo "WARN soft-deleted Key Vault(s) (not billed): $dkv"; fi
exit $fail
