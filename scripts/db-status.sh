#!/usr/bin/env bash
# Näitab replikatsiooni olekut primaaris ja replikas.
set -euo pipefail
source "$(dirname "$0")/../.env"
echo "== Primaar: ühendatud replikad (pg_stat_replication) =="
docker compose exec -T db-primary psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
  "SELECT client_addr, state, sync_state, pg_wal_lsn_diff(sent_lsn, replay_lsn) AS maha_baite FROM pg_stat_replication;"
echo "== Replika: kas on replika (t) ja kas on primaariga sünkroonis =="
docker compose exec -T db-replica psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
  "SELECT pg_is_in_recovery() AS on_replika,
          CASE WHEN pg_last_wal_receive_lsn() = pg_last_wal_replay_lsn()
               THEN 'sünkroonis (0 baiti maha)'
               ELSE pg_wal_lsn_diff(pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn())::text || ' baiti maha' END AS olek;"
echo "== Kirjete arv mõlemas =="
for s in db-primary db-replica; do
  printf "%-11s " "$s"; docker compose exec -T "$s" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT count(*) FROM wishes;"
done
