#!/usr/bin/env bash
# Käivitab varunduse kohe ja näitab tekkinud faile.
set -euo pipefail
cd "$(dirname "$0")/.."
docker compose exec -T backup backup.sh
ls -lh backups/ | tail -n 6
