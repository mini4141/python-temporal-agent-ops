#!/usr/bin/env bash
# Demo data: one finished task, so the console never starts empty. Skips when tasks exist.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
API="${1:-$API_URL_HOST}"
if [ "$(curl -sf "$API/tasks" | jget '.__len__()')" != "0" ]; then echo "seed: tasks exist, skipped"; exit 0; fi
items='["item-01","item-02","item-03","item-04","item-05","item-06","item-07","item-08","item-09","item-10"]'
curl -sf -X POST "$API/tasks" -H 'Content-Type: application/json' \
  -d "{\"title\":\"Seed: check 10 items\",\"items\":$items}" | jget '["workflow_id"]'
