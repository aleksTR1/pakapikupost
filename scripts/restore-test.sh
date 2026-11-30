#!/usr/bin/env bash
# Varunduse + taastamise automaattest:
# 1) varundus  2) testkirje lisamine  3) taastamine  4) kontroll, et testkirje kadus
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
q() { docker compose exec -T db-primary psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "$1"; }

echo "1) Teen varukoopia";              docker compose exec -T backup backup.sh
BEFORE=$(q "SELECT count(*) FROM wishes")
echo "   kirjeid enne: $BEFORE"
echo "2) Lisan testkirje (peab pärast taastamist kaduma)"
q "INSERT INTO wishes (child_name, wish) VALUES ('RESTORE-TEST', 'see kirje kaob')" >/dev/null
echo "   kirjeid nüüd: $(q "SELECT count(*) FROM wishes")"
echo "3) Taastan viimase koopia";       docker compose exec -T backup restore.sh latest.sql.gz
AFTER=$(q "SELECT count(*) FROM wishes")
echo "4) Kirjeid pärast taastamist: $AFTER"
if [ "$AFTER" = "$BEFORE" ]; then echo "✅ TEST OK – taastamine töötab"; else echo "❌ TEST FAILED"; exit 1; fi
