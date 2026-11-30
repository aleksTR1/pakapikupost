#!/bin/sh
# Taastab andmebaasi varukoopiast.
# Kasutus (hostist):
#   docker compose exec backup restore.sh                       # viimane koopia
#   docker compose exec backup restore.sh pakapikupost_2026-12-01_03-00-00.sql.gz
set -eu

FILE="${1:-latest.sql.gz}"
case "$FILE" in /*) ;; *) FILE="/backups/$FILE" ;; esac

if [ ! -f "$FILE" ]; then
  echo "[restore] Faili ei leitud: $FILE"
  echo "[restore] Saadaolevad koopiad:"; ls -lh /backups/*.sql.gz 2>/dev/null || true
  exit 1
fi

echo "[restore] Kontrollin arhiivi: $FILE"
gzip -t "$FILE"

echo "[restore] Taastan andmebaasi '$PGDATABASE' hostis '$PGHOST'..."
gunzip -c "$FILE" | psql -v ON_ERROR_STOP=1 --quiet --single-transaction >/dev/null
ROWS=$(psql -tAc "SELECT count(*) FROM wishes")
echo "[restore] OK $(date -Iseconds) – taastatud $(basename "$FILE"), tabelis wishes on $ROWS kirjet."
