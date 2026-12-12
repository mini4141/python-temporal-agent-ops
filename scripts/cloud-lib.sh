#!/usr/bin/env bash
# Shared cloud helpers (Azure). Source after lib.sh.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
RG=rg-python-temporal-agent-ops
TAG_PROJECT=python-temporal-agent-ops
mkdir -p "$ROOT/.local"
TF_DATA_DIR="$(winpath "$ROOT/.local/tfdata")"
export TF_DATA_DIR
export TF_CLI_ARGS_apply="-input=false" AZURE_CORE_ONLY_SHOW_ERRORS=1
export AZURE_EXTENSION_USE_DYNAMIC_INSTALL=yes_without_prompt
az_check() {
  SUB="$(az account show --query id -o tsv 2>/dev/null | tr -d '\r')" || { echo "az login is required (az account show failed)" >&2; return 1; }
  [ -n "$SUB" ] || { echo "no subscription selected" >&2; return 1; }
  export SUB ARM_SUBSCRIPTION_ID="$SUB"
}
tf() { (cd "$ROOT/infra" && terraform "$@"); }
out() { tf output -raw "$1" | tr -d '\r'; }
# Removes ids, keys and addresses from CLI output before it is saved as proof.
redact() {
  sed -E "s/${SUB:-no-sub}/<SUBSCRIPTION_ID>/g; s/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/<ID>/g;
          s/[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/<IP>/g; s/(password=|key=)[^ \"&]+/\1<REDACTED>/Ig;
          s/(InstrumentationKey=)[^;\"]+/\1<REDACTED>/g"
}
