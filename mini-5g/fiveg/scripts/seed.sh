#!/usr/bin/env bash
set -euo pipefail
count="${1:-3}"
for i in {1..90}; do
  if docker exec mini5g-mongo mongosh --quiet --eval 'db.adminCommand({ping:1}).ok' | grep -qx 1; then
    exec docker exec -e UE_COUNT="$count" mini5g-mongo mongosh --quiet /seed/seed.js
  fi
  sleep 2
done
echo "MongoDB non disponible" >&2; exit 1
