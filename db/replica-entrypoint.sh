#!/bin/sh
# PostgreSQL Hot Standby replika (Streaming Replication).
# Esimesel käivitusel kloonitakse primaarist pg_basebackup'iga,
# -R loob standby.signal faili + primary_conninfo seadistuse.
set -e

: "${PGDATA:=/var/lib/postgresql/data/pgdata}"
: "${PRIMARY_HOST:=db-primary}"
export PGPASSWORD="$REPLICATION_PASSWORD"

if [ ! -s "$PGDATA/PG_VERSION" ]; then
  echo "[replica] Andmekaust tühi – kloonin primaarist ($PRIMARY_HOST)..."
  rm -rf "$PGDATA"
  mkdir -p "$PGDATA"
  chmod 700 "$PGDATA"
  until pg_basebackup -h "$PRIMARY_HOST" -p 5432 -U "$REPLICATION_USER" \
        -D "$PGDATA" -Fp -Xs -P -R; do
    echo "[replica] Primaar pole veel valmis, proovin 3s pärast uuesti..."
    rm -rf "${PGDATA:?}"/*
    sleep 3
  done
  echo "[replica] Kloonimine valmis."
else
  echo "[replica] Olemasolev andmekaust leitud, käivitan."
fi

chmod 700 "$PGDATA"
exec postgres -D "$PGDATA" \
  -c hot_standby=on \
  -c listen_addresses='*' \
  -c log_line_prefix='%m [%p] %u@%d '
