#!/usr/bin/env bash
# Näitab replikatsiooni olekut primaaris ja replikas.
set -euo pipefail
source "$(dirname "$0")/../.env"
echo "== Primaar: ühendatud replikad (pg_stat_replication) =="
docker compose exec -T db-primary psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
  "SELECT client_addr, application_name, state, sync_state, replay_lag FROM pg_stat_replication;"
echo "== Replika: kas on taastereziimis (t = replika) ja viivitus =="
docker compose exec -T db-replica psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
  "SELECT pg_is_in_recovery() AS on_replika, now() - pg_last_xact_replay_timestamp() AS viivitus;"
echo "== Kirjete arv mõlemas =="
for s in db-primary db-replica; do
  printf "%-11s " "$s"; docker compose exec -T "$s" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT count(*) FROM wishes;"
done
