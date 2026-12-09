#!/usr/bin/env bash
# Täielik automaattest (sama, mis live-demol): käivita pärast `docker compose up -d --build`.
# Kasutus: ./scripts/e2e-test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
source .env
URL="https://localhost:${HTTPS_PORT:-443}"
PASS=0; FAIL=0
ok()   { echo "  ✅ $1"; PASS=$((PASS+1)); }
bad()  { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
check(){ local name="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi; }
sql()  { docker compose exec -T "${2:-db-primary}" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "$1"; }
gf()   { curl -s -u "${GRAFANA_ADMIN_USER:-admin}:$GRAFANA_ADMIN_PASSWORD" "http://localhost:${GRAFANA_PORT:-3000}$1"; }
wish() { curl -sk -o /dev/null -w '%{http_code}' -X POST "$URL/wishes" --data-urlencode "child_name=$1" \
           --data-urlencode "city=Tallinn" --data-urlencode "wish=$2" --data-urlencode "category=muu"; }

echo "== 0. Ootan, kuni teenused on terved"
for i in $(seq 1 60); do
  H=$(docker inspect -f '{{.State.Health.Status}}' app1 app2 db-primary db-replica lb-nginx 2>/dev/null | grep -c healthy || true)
  [ "$H" = "5" ] && break; sleep 3
done
docker compose ps --format 'table {{.Name}}\t{{.Status}}'
[ "$H" = "5" ] && ok "app1, app2, db-primary, db-replica, nginx = healthy" || bad "kõik teenused pole healthy ($H/5)"

echo "== 1. HTTPS ja veeb"
check "HTTP → HTTPS 301" bash -c "curl -s -o /dev/null -w '%{http_code}' http://localhost:${HTTP_PORT:-80}/ | grep -q 301"
check "HTTPS avaleht 200" bash -c "curl -sk -o /dev/null -w '%{http_code}' $URL/ | grep -q 200"
check "TLS sertifikaat (CN=$DOMAIN)" bash -c "echo | openssl s_client -connect localhost:${HTTPS_PORT:-443} 2>/dev/null | openssl x509 -noout -subject | grep -q '$DOMAIN'"
check "HSTS päis" bash -c "curl -skI $URL/ | grep -qi strict-transport-security"
check "/metrics pole väljast nähtav (404)" bash -c "curl -sk -o /dev/null -w '%{http_code}' $URL/metrics | grep -q 404"
CODE=$(wish "E2E-test" "Automaattesti soov"); [ "$CODE" = "302" ] && ok "Vormi sisestus (POST → 302)" || bad "Vormi sisestus ($CODE)"

echo "== 2. Koormusjaotus"
OUT=$(seq 200 | xargs -P 20 -I{} curl -sk -o /dev/null -w '%{http_code} %header{x-app-node}\n' "$URL/" | sort | uniq -c); echo "$OUT"
echo "$OUT" | grep -q "app1" && echo "$OUT" | grep -q "app2" && ok "Liiklus jaotub app1 ja app2 vahel" || bad "Liiklus ei jaotu"
echo "$OUT" | grep -vq " 200 " && bad "Koormustestis oli mitte-200 vastuseid" || ok "200 päringut, kõik HTTP 200"

echo "== 3. Andmebaas ja replikatsioon"
[ "$(sql "SELECT count(*) FROM wishes WHERE child_name='E2E-test'")" -ge 1 ] && ok "Kirje jõudis primaari" || bad "Kirjet pole primaaris"
sleep 2
[ "$(sql "SELECT count(*) FROM wishes WHERE child_name='E2E-test'" db-replica)" -ge 1 ] && ok "Kirje replikeeriti replikasse" || bad "Kirjet pole replikas"
[ "$(sql "SELECT state FROM pg_stat_replication LIMIT 1")" = "streaming" ] && ok "Replikatsioon: streaming" || bad "Replikatsioon ei tööta"
[ "$(sql "SELECT pg_is_in_recovery()" db-replica)" = "t" ] && ok "Replika on Hot Standby (read-only)" || bad "Replika pole standby"

echo "== 4. Varundus ja taastamine"
ls backups/*.sql.gz >/dev/null 2>&1 && ok "Automaatne varukoopia tehti käivitusel" || bad "Automaatset varukoopiat pole"
./scripts/restore-test.sh && ok "Varundus + taastamine (restore-test.sh)" || bad "restore-test.sh ebaõnnestus"

echo "== 5. Tõrkekindlus: docker stop app1"
docker stop app1 >/dev/null; sleep 1
OUT=$(for i in $(seq 1 20); do curl -sk -o /dev/null -w '%{http_code} %header{x-app-node}\n' "$URL/"; done | sort | uniq -c); echo "$OUT"
echo "$OUT" | grep -vq " 200 " && bad "app1 maas: leht andis vigu" || ok "app1 maas: 20/20 päringut HTTP 200 (app2)"
CODE=$(wish "Failover-test" "Sisestus ajal, kui app1 on maas"); [ "$CODE" = "302" ] && ok "Sisestus töötab ka app1-ta" || bad "Sisestus app1-ta ($CODE)"
sleep 30
gf "/api/datasources/proxy/uid/prometheus/api/v1/alerts" | grep -q '"AppServerDown"' && ok "Prometheus alert AppServerDown käivitus" || bad "Alert AppServerDown puudub"
docker start app1 >/dev/null; sleep 15
check "app1 tuli tagasi (healthy)" bash -c "docker inspect -f '{{.State.Health.Status}}' app1 | grep -q healthy"

echo "== 6. Replika rike: lugemine lülitub primaarile"
docker stop db-replica >/dev/null; sleep 2
check "Leht töötab ka replikata" bash -c "curl -sk -o /dev/null -w '%{http_code}' $URL/ | grep -q 200"
docker start db-replica >/dev/null; sleep 10

echo "== 7. Monitooring ja logid"
curl -sk -o /dev/null "$URL/demo/error"; sleep 12
T=$(gf "/api/datasources/proxy/uid/prometheus/api/v1/targets")
for job in app nginx postgres cadvisor; do
  echo "$T" | python3 -c "import sys,json;t=[x for x in json.load(sys.stdin)['data']['activeTargets'] if x['labels']['job']=='$job'];sys.exit(0 if t and all(x['health']=='up' for x in t) else 1)" \
    && ok "Prometheus target '$job' UP" || bad "Prometheus target '$job' pole UP"
done
N=$(gf "/api/datasources/proxy/uid/prometheus/api/v1/query?query=max(up%7Bjob%3D%22app%22%2Cinstance%3D%22app1%3A6001%22%7D)%20or%20vector(0)" | python3 -c "import sys,json;print(len(json.load(sys.stdin)['data']['result']))")
[ "$N" = "1" ] && ok "Grafana oleku paneel näitab ühte väärtust (ÜLEVAL/MAAS)" || bad "Oleku paneelil $N väärtust"
gf "/api/dashboards/uid/pakapikupost" | grep -q "Päkapiku Post" && ok "Grafana töölaud on provisioned" || bad "Grafana töölauda pole"
gf "/api/datasources/proxy/uid/loki/loki/api/v1/label/service/values" | grep -q nginx && ok "Loki saab Nginx logisid" || bad "Lokis pole Nginx logisid"
NOW=$(date +%s)000000000; START=$(( $(date +%s) - 600 ))000000000
gf "/api/datasources/proxy/uid/loki/loki/api/v1/query_range?query=%7Bservice%3D~%22app1%7Capp2%22%7D%20%7C%3D%20%22komistas%22&start=$START&end=$NOW" \
  | grep -q komistas && ok "500 viga (/demo/error) on Lokis näha" || bad "500 viga ei jõudnud Lokisse"
Q=$(gf "/api/datasources/proxy/uid/prometheus/api/v1/query?query=sum(app_http_requests_total)")
echo "$Q" | grep -q '"value"' && ok "Rakenduse mõõdikud Prometheuses ($(echo "$Q" | python3 -c 'import sys,json;print(json.load(sys.stdin)["data"]["result"][0]["value"][1])' 2>/dev/null) päringut)" || bad "Rakenduse mõõdikuid pole"

echo "== 8. Käsitsi DB failover (replika → primaar)"
echo jah | ./scripts/db-promote-replica.sh
for i in $(seq 1 10); do CODE=$(wish "Pärast-DB-failoverit" "Uus primaar töötab"); [ "$CODE" = "302" ] && break; sleep 3; done
[ "$(sql "SELECT count(*) FROM wishes WHERE child_name='Pärast-DB-failoverit'" db-replica)" -ge 1 ] && ok "Uus kirje on uues primaaris (endine replika)" || bad "Uut kirjet pole uues primaaris" [ "$CODE" = "302" ] && ok "Pärast DB failoverit salvestamine töötab" || bad "Pärast DB failoverit ($CODE)"

echo; echo "================ TULEMUS: $PASS OK, $FAIL VIGA ================"
[ "$FAIL" -eq 0 ]
