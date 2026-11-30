#!/bin/sh
# pg_dump varukoopia -> /backups/<db>_<aeg>.sql.gz
# Vana koopiate kustutamine pärast BACKUP_RETENTION_DAYS päeva.
set -eu

BACKUP_DIR=/backups
RETENTION="${BACKUP_RETENTION_DAYS:-7}"
STAMP=$(date +%Y-%m-%d_%H-%M-%S)
FILE="$BACKUP_DIR/${PGDATABASE}_${STAMP}.sql.gz"
TMP="$FILE.partial"

mkdir -p "$BACKUP_DIR"
START=$(date +%s)

# --clean --if-exists: taastamisel kirjutatakse olemasolevad tabelid üle
if pg_dump --clean --if-exists --no-owner --no-privileges | gzip -9 > "$TMP"; then
  # Kontroll: arhiiv on terve ja sisaldab dump'i lõpu märget
  if gzip -t "$TMP" && gunzip -c "$TMP" | tail -n 5 | grep -q "PostgreSQL database dump complete"; then
    mv "$TMP" "$FILE"
    SIZE=$(du -h "$FILE" | cut -f1)
    echo "[backup] OK $(date -Iseconds) fail=$(basename "$FILE") suurus=$SIZE kestus=$(( $(date +%s) - START ))s"
  else
    rm -f "$TMP"
    echo "[backup] ERROR $(date -Iseconds) varukoopia kontroll ebaõnnestus" >&2
    exit 1
  fi
else
  rm -f "$TMP"
  echo "[backup] ERROR $(date -Iseconds) pg_dump ebaõnnestus" >&2
  exit 1
fi

# Vanade koopiate kustutamine
DELETED=$(find "$BACKUP_DIR" -name "${PGDATABASE}_*.sql.gz" -type f -mtime +"$RETENTION" -print -delete | wc -l)
[ "$DELETED" -gt 0 ] && echo "[backup] Kustutatud $DELETED vana koopiat (> $RETENTION päeva)"

# "latest" viide mugavaks taastamiseks
ln -sf "$(basename "$FILE")" "$BACKUP_DIR/latest.sql.gz" 2>/dev/null || cp "$FILE" "$BACKUP_DIR/latest.sql.gz"
exit 0
