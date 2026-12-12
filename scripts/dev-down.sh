#!/usr/bin/env bash
# Stop the local stack and remove its containers, network and volume.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
docker compose down -v --remove-orphans
