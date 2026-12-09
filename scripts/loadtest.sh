#!/usr/bin/env bash
# Koormustest: saadab N päringut paralleelselt ja näitab, kumb nodi vastas.
#
# Kasutus: ./scripts/loadtest.sh [päringuid=1000] [paralleelsus=10] [päringut/s=150] [url=https://localhost]
#   ./scripts/loadtest.sh                  # 1000 päringut, ~150/s – ilus graafik Grafanas, kõik 200
#   ./scripts/loadtest.sh 3000 20 0        # 0 = piiramatu kiirus -> Nginx rate limit annab 429 (ülekoormuskaitse)
#
# Nginxi limiit on 200 päringut/s ühelt IP-lt, seega vaikimisi 150/s jääb sellest alla.
set -euo pipefail
N="${1:-1000}"; C="${2:-10}"; RATE="${3:-150}"; URL="${4:-https://localhost}"

if [ "$RATE" -gt 0 ]; then
  PAUSE=$(awk -v c="$C" -v r="$RATE" 'BEGIN{printf "%.3f", c/r}')
  echo "▶ $N päringut, $C paralleelselt, kuni ~$RATE päringut/s -> $URL"
else
  PAUSE=0
  echo "▶ $N päringut, $C paralleelselt, PIIRAMATU kiirus -> $URL (oota 429 = ülekoormuskaitse)"
fi

START=$(date +%s)
seq "$N" | xargs -P "$C" -I{} sh -c \
  'curl -sk -o /dev/null -w "%{http_code} %header{x-app-node}\n" "$1"; sleep "$2"' _ "$URL/" "$PAUSE" \
  | sort | uniq -c
echo "⏱  Kestus: $(( $(date +%s) - START ))s"
echo "Vaata Grafanat: http://localhost:3000  (paneel 'Päringud sekundis nodi kaupa')"
