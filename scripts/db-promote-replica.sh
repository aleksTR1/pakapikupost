#!/usr/bin/env bash
# KÄSITSI FAILOVER: edutab replika uueks primaariks (kasuta, kui db-primary on hävinud).
# Pärast seda suunatakse rakendused uuele primaarile (DB_HOST=db-replica).
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
read -r -p "Kas oled kindel, et soovid replika edutada primaariks? (jah/ei) " ans
[ "$ans" = "jah" ] || { echo "Katkestatud."; exit 1; }

echo "1) Peatan vana primaari (split-brain vältimiseks)"; docker compose stop db-primary || true
echo "2) Edutan replika"; docker compose exec -T db-replica psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT pg_promote(wait => true);"
echo "3) Kontroll"; docker compose exec -T db-replica psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT CASE WHEN pg_is_in_recovery() THEN 'VEEL REPLIKA' ELSE 'NÜÜD PRIMAAR' END;"
echo "4) Suunan rakendused ja varunduse uuele primaarile"
docker compose -f docker-compose.yml -f docker-compose.failover.yml up -d --no-deps app1 app2 backup
echo "5) Ootan, kuni rakendused on terved, ja värskendan Nginxi (uued konteineri IP-d)"
for i in $(seq 1 30); do
  [ "$(docker inspect -f '{{.State.Health.Status}}' app1 app2 | grep -c healthy)" = "2" ] && break; sleep 2
done
docker compose exec -T nginx nginx -s reload
sleep 2
echo "✅ Failover tehtud. Vaata docs/HA_PLAN.md – kuidas vana primaar uueks replikaks tagasi ehitada."
