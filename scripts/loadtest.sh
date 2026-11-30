#!/usr/bin/env bash
# Koormustest: saadab N päringut paralleelselt ja näitab, kumb nodi vastas.
# Kasutus: ./scripts/loadtest.sh [päringuid=500] [paralleelsus=20] [url=https://localhost]
set -euo pipefail
N="${1:-500}"; C="${2:-20}"; URL="${3:-https://localhost}"

echo "▶ $N päringut, $C paralleelselt -> $URL"
START=$(date +%s)
seq "$N" | xargs -P "$C" -I{} curl -sk -o /dev/null -w '%{http_code} %header{x-app-node}\n' "$URL/" \
  | sort | uniq -c
echo "⏱  Kestus: $(( $(date +%s) - START ))s"
echo "Vaata Grafanat: http://localhost:3000  (paneel 'Päringud sekundis nodi kaupa')"
