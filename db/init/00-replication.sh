#!/bin/bash
# Loob replikatsiooni kasutaja ja lubab replikatsiooniühendused sisevõrgust.
# Käivitub ainult siis, kui andmebaas luuakse esimest korda (tühi volume).
set -euo pipefail

echo "[init] Loon replikatsiooni rolli '${REPLICATION_USER}'"
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    CREATE ROLE ${REPLICATION_USER} WITH REPLICATION LOGIN PASSWORD '${REPLICATION_PASSWORD}';
EOSQL

echo "host replication ${REPLICATION_USER} all scram-sha-256" >> "$PGDATA/pg_hba.conf"
echo "[init] pg_hba.conf uuendatud (replication lubatud)."
