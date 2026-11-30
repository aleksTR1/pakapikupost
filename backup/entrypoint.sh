#!/bin/sh
# Varunduskonteiner: seadistab cron'i ja jookseb esiplaanil.
set -e

# cron ei päri konteineri keskkonnamuutujaid -> salvestame need faili
env | grep -E '^(PG|BACKUP_|TZ)' | sed 's/^/export "/; s/$/"/' > /etc/backup.env
chmod 600 /etc/backup.env

SCHEDULE="${BACKUP_CRON:-0 3 * * *}"
echo "$SCHEDULE . /etc/backup.env && /usr/local/bin/backup.sh > /proc/1/fd/1 2>/proc/1/fd/2" > /etc/crontabs/root

echo "[backup] Ajakava: '$SCHEDULE'  | Säilitus: ${BACKUP_RETENTION_DAYS:-7} päeva | Sihtkaust: /backups"

# Esimene varukoopia kohe käivitumisel (kui DB on valmis)
until pg_isready -q; do echo "[backup] Ootan andmebaasi..."; sleep 2; done
/usr/local/bin/backup.sh || echo "[backup] ERROR: esimene varundus ebaõnnestus"

exec crond -f -l 8
