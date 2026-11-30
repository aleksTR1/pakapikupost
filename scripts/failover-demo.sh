#!/usr/bin/env bash
# Demo: peatab app1, näitab et teenus töötab app2 peal, käivitab app1 tagasi.
set -euo pipefail
URL="${1:-https://localhost}"
probe() { for i in $(seq 1 6); do curl -sk -o /dev/null -w '  HTTP %{http_code} <- %header{x-app-node}\n' "$URL/"; done; }

echo "== 1) Mõlemad nodid töötavad =="; probe
echo; echo "== 2) docker stop app1 =="; docker stop app1 >/dev/null; sleep 2; probe
echo; echo "== 3) Uus sisestus, kui app1 on maas =="
curl -sk -o /dev/null -w "POST /wishes -> HTTP %{http_code}\n" -X POST "$URL/wishes" \
  --data-urlencode "child_name=Failover-test" --data-urlencode "city=Tallinn" \
  --data-urlencode "wish=Teenus jäi tööle ka ühe serveriga" --data-urlencode "category=muu"
echo; echo "== 4) docker start app1 =="; docker start app1 >/dev/null; sleep 8; probe
echo; echo "✅ Valmis. Grafanas on näha app1 'MAAS' periood ja liikluse üleminek app2-le."
