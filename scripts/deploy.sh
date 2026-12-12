#!/usr/bin/env bash
# Deploy to Azure: platform (Terraform), images to ACR, container apps (Terraform), migrations + seed,
# then the crash and resume demo against the cloud Temporal.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
TAG="${IMAGE_TAG:-v1}"
echo "== $(date -u +%FT%TZ) deploy start (subscription from az account show)"

echo "== 1. terraform apply: group, network, ACR, Postgres, Redis, Key Vault, App Insights, Container Apps environment"
tf init -input=false >/dev/null
# on a re-run the apps already exist: keep them (deploy_apps=false would delete them)
APPS=false; tf state list 2>/dev/null | grep -q '^azurerm_container_app\.app' && APPS=true
tf apply -auto-approve -var "subscription_id=$SUB" -var "deploy_apps=$APPS" -var "image_tag=$TAG"

echo "== 2. images to ACR"
ACR="$(out acr_name)"; LOGIN="$(out acr_login_server)"
az acr login --subscription "$SUB" -n "$ACR" >/dev/null
docker compose build api worker console
for img in app worker console; do
  docker tag "tao/$img:local" "$LOGIN/tao/$img:$TAG"
  docker push -q "$LOGIN/tao/$img:$TAG"
done
for src in temporalio/auto-setup:1.29.7 temporalio/ui:2.60.1; do
  az acr import --subscription "$SUB" -n "$ACR" --source "docker.io/$src" --image "$src" --force >/dev/null
done
az acr repository list --subscription "$SUB" -n "$ACR" -o tsv

echo "== 3. terraform apply: container apps (migrations run when the api starts)"
tf apply -auto-approve -var "subscription_id=$SUB" -var deploy_apps=true -var "image_tag=$TAG"
CONSOLE="$(out console_url)"
cat > .local/cloud.env <<EOF
CONSOLE_URL=$CONSOLE
API_URL_HOST=$CONSOLE/api
TEMPORAL_UI_URL=$(out temporal_ui_url)
TOOLS_URL_HOST=$(out tools_url)
EOF
source .local/cloud.env
wait_http "$API_URL_HOST/healthz" 150
bash scripts/seed.sh "$API_URL_HOST"
echo "== $(date -u +%FT%TZ) deploy done: console $CONSOLE_URL"
