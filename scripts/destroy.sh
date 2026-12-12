#!/usr/bin/env bash
# Destroy everything. Idempotent: safe to re-run, also after a failed deploy.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
if [ "$(az group exists -n "$RG" --subscription "$SUB")" = "true" ]; then
  # stop the workloads first: scale every container app to zero
  for app in $(az containerapp list --subscription "$SUB" -g "$RG" --query '[].name' -o tsv 2>/dev/null | tr -d '\r'); do
    az containerapp update --subscription "$SUB" -g "$RG" -n "$app" --min-replicas 0 -o none 2>/dev/null || true
  done
  # empty the registry
  for r in $(az acr list -g "$RG" --subscription "$SUB" --query '[].name' -o tsv 2>/dev/null | tr -d '\r'); do
    for repo in $(az acr repository list -n "$r" --subscription "$SUB" -o tsv 2>/dev/null | tr -d '\r'); do
      az acr repository delete -n "$r" --subscription "$SUB" --repository "$repo" --yes >/dev/null 2>&1 || true
    done
    docker logout "$r.azurecr.io" >/dev/null 2>&1 || true
  done
  if [ -d "$ROOT/.local/tfdata" ]; then
    tf destroy -auto-approve -input=false -var "subscription_id=$SUB" -var deploy_apps=true || true
  fi
  # anything Terraform lost track of goes with the resource group
  if [ "$(az group exists -n "$RG" --subscription "$SUB")" = "true" ]; then
    az group delete -n "$RG" --subscription "$SUB" --yes
  fi
fi
# soft-deleted Key Vaults keep their name reserved; purge ours
for kv in $(az keyvault list-deleted --subscription "$SUB" --query "[?properties.tags.Project=='$TAG_PROJECT'].name" -o tsv 2>/dev/null | tr -d '\r'); do
  az keyvault purge --subscription "$SUB" --name "$kv" >/dev/null 2>&1 || true
done
rm -f "$ROOT/.local/cloud.env"
echo "destroy finished"
