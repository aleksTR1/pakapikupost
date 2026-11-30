# Administraatori juhend (Admin Manual) – Päkapiku Post

Juhend on kirjutatud nii, et süsteemi saab **nullist püsti panna** ainult selle dokumendi järgi.

## Sisukord
1. [Nõuded](#1-nõuded)
2. [Paigaldus nullist](#2-paigaldus-nullist)
3. [Seadistus (.env)](#3-seadistus-env)
4. [Igapäevane haldus](#4-igapäevane-haldus)
5. [HTTPS ja sertifikaadid](#5-https-ja-sertifikaadid)
6. [Koormusjaotus ja tõrkesiire](#6-koormusjaotus-ja-tõrkesiire)
7. [Varundus ja taastamine](#7-varundus-ja-taastamine)
8. [Replikatsioon ja DB failover](#8-replikatsioon-ja-db-failover)
9. [Monitooring ja logid](#9-monitooring-ja-logid)
10. [Uuendamine ja skaleerimine](#10-uuendamine-ja-skaleerimine)
11. [Tõrkeotsing](#11-tõrkeotsing)

---

## 1. Nõuded

| | Miinimum | Soovituslik |
|---|---|---|
| OS | Linux (Ubuntu 22.04/24.04, Debian 12), Windows 11 + WSL2, macOS | Ubuntu 24.04 LTS |
| CPU / RAM | 2 vCPU / 4 GB | 4 vCPU / 8 GB |
| Ketas | 10 GB vaba | 20 GB+ (varukoopiad, logid) |
| Tarkvara | Docker Engine 24+, Docker Compose v2, git, curl ≥ 7.84 | – |
| Vabad pordid | 80, 443, 3000 | – |

> **cAdvisor** vajab ligipääsu `/var/lib/docker` ja `/sys` kaustadele – täisfunktsionaalne Linuxil. Docker Desktopis (Mac/Windows) võivad konteinerite CPU/RAM graafikud olla osalised; ülejäänud süsteem töötab.

Dockeri paigaldus (Ubuntu):
```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER && newgrp docker
docker compose version
```

## 2. Paigaldus nullist

```bash
# 1. Kood
git clone <repo-url> pakapikupost
cd pakapikupost

# 2. Seadistus – MUUDA KÕIK PAROOLID
cp .env.example .env
nano .env

# 3. Skriptid käivitatavaks (kui git ei säilitanud õigusi)
chmod +x scripts/*.sh

# 4. Käivitus (ehitab app, nginx ja backup image'id)
docker compose up -d --build

# 5. Kontroll
docker compose ps                     # kõik "running", app/db "healthy"
curl -k -I https://localhost          # HTTP/2 200 + X-App-Node päis
./scripts/db-status.sh                # replika "streaming"
ls -lh backups/                       # esimene varukoopia on kohe olemas
```

Käivitusjärjekord (hoolitseb `depends_on` + healthcheck):
`db-primary (healthy)` → `db-replica` (kloonib `pg_basebackup`'iga) + `backup` + `app1/app2` → `nginx` → monitooring.

Esimesel käivitusel:
- `db/init/00-replication.sh` loob replikatsiooni rolli ja lubab selle `pg_hba.conf`-is;
- `db/init/01-schema.sql` loob tabeli `wishes` ja 3 näidiskirjet;
- Nginx genereerib self-signed sertifikaadi volume'i `certs`;
- Grafana laeb datasource'id ja töölaua automaatselt (`monitoring/grafana/provisioning`).

Domeeninimi (valikuline): lisa `/etc/hosts` (Windows: `C:\Windows\System32\drivers\etc\hosts`):
```
127.0.0.1  pakapikupost.local
```

## 3. Seadistus (.env)

| Muutuja | Vaikimisi | Kirjeldus |
|---|---|---|
| `DOMAIN` | `pakapikupost.local` | Sertifikaadi CN/SAN |
| `HTTP_PORT` / `HTTPS_PORT` | 80 / 443 | Välised pordid |
| `POSTGRES_DB/USER/PASSWORD` | – | Rakenduse andmebaas ja kasutaja |
| `REPLICATION_USER/PASSWORD` | `replicator` | Streaming replication roll |
| `DB_READ_HOST` | `db-replica` | Kust rakendus loeb (`db-primary` = replikat ei kasutata lugemiseks) |
| `BACKUP_CRON` | `*/5 * * * *` | Varunduse ajakava (toodangus `0 3 * * *`) |
| `BACKUP_RETENTION_DAYS` | 7 | Mitu päeva koopiaid hoitakse |
| `GRAFANA_ADMIN_USER/PASSWORD` | `admin` / – | Grafana sisselogimine |

> ⚠️ DB paroolid ja replikatsiooni roll luuakse **ainult esimesel käivitusel**. Kui muudad neid hiljem, tee kas `ALTER ROLE ... PASSWORD` käsitsi või alusta puhtalt (`docker compose down -v` – **kustutab andmed!**).

## 4. Igapäevane haldus

```bash
docker compose ps                         # olek
docker compose logs -f --tail=100 nginx   # logid (või: app1 app2 db-primary backup)
docker compose restart app1               # ühe teenuse restart
docker compose stop / start               # peatamine / käivitamine (andmed jäävad)
docker compose down                       # konteinerid maha (volume'id jäävad)
docker compose down -v                    # ⚠️ KÕIK maha koos andmetega
docker compose exec db-primary psql -U pakapikk -d pakapikupost   # SQL konsool
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload   # Nginx conf reload
curl -X POST http://127.0.0.1:9090/-/reload                      # Prometheuse conf reload
```

## 5. HTTPS ja sertifikaadid

**Vaikimisi (self-signed):** `nginx/40-generate-cert.sh` loob esimesel käivitusel RSA-2048 sertifikaadi (825 päeva, SAN: `DOMAIN`, `localhost`, `127.0.0.1`) volume'i `certs`. Kontroll:
```bash
openssl s_client -connect localhost:443 -servername pakapikupost.local </dev/null 2>/dev/null | openssl x509 -noout -subject -dates
```

**Sertifikaadi uuendamine/vahetamine:**
```bash
docker compose exec nginx rm /etc/nginx/certs/fullchain.pem /etc/nginx/certs/privkey.pem
docker compose restart nginx          # luuakse uus
```

**Let's Encrypt (avalik domeen, port 80 internetist kättesaadav):**
```bash
sudo apt install certbot
docker compose stop nginx
sudo certbot certonly --standalone -d sinu.domeen.ee
docker run --rm -v pakapikupost_certs:/certs -v /etc/letsencrypt:/le:ro alpine \
  sh -c "cp -L /le/live/sinu.domeen.ee/fullchain.pem /le/live/sinu.domeen.ee/privkey.pem /certs/"
docker compose start nginx
```
Skript ei kirjuta olemasolevat sertifikaati üle. Uuendus iga 60 päeva järel (cron + sama `cp` + `nginx -s reload`).

## 6. Koormusjaotus ja tõrkesiire

`nginx/nginx.conf`:
- `upstream app_backend` – Round-Robin `app1:6001` ja `app2:6002` (Least Connections: eemalda `#` real `least_conn;`).
- `resolve` + Dockeri DNS – Nginx käivitub ka siis, kui üks app on maas, ja võtab selle automaatselt tagasi.
- `max_fails=2 fail_timeout=10s` – vigane server jäetakse 10 s vahele.
- `proxy_next_upstream error timeout http_502 http_503 http_504` – kui päring ebaõnnestub, proovitakse kohe teist serverit → kasutaja viga ei näe.
- Rate limit: 200 päringut/s IP kohta (burst 400), ülekoormusel HTTP 429.
- Iga vastus sisaldab päiseid `X-App-Node` (rakendus) ja `X-Upstream` (Nginx valitud IP:port).

Test: `./scripts/failover-demo.sh` või käsitsi `docker stop app1` → `curl -k https://localhost` → `docker start app1`.

Rakendusserverite lisamine (nt app3): kopeeri `docker-compose.yml`-is `app2` plokk → `app3`, `PORT: 6003`, lisa `nginx.conf` upstreami `server app3:6003 resolve ...;` ja Prometheuse `prometheus.yml`-i target → `docker compose up -d --build`.

## 7. Varundus ja taastamine

### Kuidas töötab
- Konteiner `db-backup` käivitab cron'iga (`BACKUP_CRON`) skripti `backup/backup.sh`.
- `pg_dump --clean --if-exists` → `gzip -9` → `backups/pakapikupost_YYYY-MM-DD_HH-MM-SS.sql.gz`.
- Iga koopia **kontrollitakse** (`gzip -t` + dump'i lõpumärge), poolik fail kustutatakse.
- `latest.sql.gz` viitab alati viimasele koopiale; vanemad kui `BACKUP_RETENTION_DAYS` kustutatakse.
- Tulemus logitakse (`[backup] OK ...` / `[backup] ERROR ...`) → nähtav Grafanas paneelil „Andmebaas + varundus“.
- Esimene varukoopia tehakse kohe konteineri käivitumisel.

### Käsitsi varundus
```bash
./scripts/backup-now.sh
# või: docker compose exec backup backup.sh
```

### Taastamine
```bash
ls -lh backups/                                              # vali koopia
docker compose exec backup restore.sh                        # viimane (latest.sql.gz)
docker compose exec backup restore.sh pakapikupost_2026-12-09_03-00-00.sql.gz
```
Taastamine toimub ühes tehingus (`--single-transaction`) – kui midagi läheb valesti, jääb DB endisesse olekusse. Taastatud andmed replikeeritakse automaatselt ka replikasse.

### Taastamise automaattest
```bash
./scripts/restore-test.sh
# 1) varundus 2) testkirje lisamine 3) taastamine 4) kontroll, et testkirje kadus → "✅ TEST OK"
```

### Täielik katastroof (volume kadunud)
```bash
docker compose down
docker volume rm pakapikupost_pg_primary_data pakapikupost_pg_replica_data
docker compose up -d                  # tühi DB + skeem
docker compose exec backup restore.sh pakapikupost_<aeg>.sql.gz
```

### Varukoopiad teise asukohta (soovitus toodangusse)
`backups/` kaust tuleb sünkroniseerida väljapoole hosti (3-2-1 reegel), nt:
```bash
# crontab -e (hostis)
30 3 * * * rclone sync /opt/pakapikupost/backups remote:pakapikupost-backups
```

## 8. Replikatsioon ja DB failover

Põhjalik plaan: [HA_PLAN.md](HA_PLAN.md). Lühidalt:

- `db-primary` töötab `wal_level=replica`, `max_wal_senders=10`, `wal_keep_size=256MB`.
- `db-replica` kloonib end esimesel käivitusel `pg_basebackup -R`-ga ja jookseb **Hot Standby** režiimis (ainult lugemine).
- Rakendus kirjutab primaari, loeb replikast; kui replika on maas → loeb automaatselt primaarist (`app_db_read_fallback_total` mõõdik). Pärast salvestamist loetakse primaarist (`?fresh=1`), et kasutaja näeks oma kirjet kohe.

Olek:
```bash
./scripts/db-status.sh
```

**Käsitsi failover** (primaar hävinud):
```bash
./scripts/db-promote-replica.sh
# peatab vana primaari → pg_promote() → rakendused + varundus suunatakse db-replica peale
```
Pärast failover'it tuleb käivitada kõik edasised `docker compose` käsud kujul
`docker compose -f docker-compose.yml -f docker-compose.failover.yml ...`, kuni vana primaar on uueks replikaks taastatud (vt HA_PLAN.md p 5).

**Replika uuesti ehitamine** (nt kui see jäi liiga maha):
```bash
docker compose stop db-replica
docker compose rm -f db-replica
docker volume rm pakapikupost_pg_replica_data
docker compose up -d db-replica        # kloonib uuesti
```

## 9. Monitooring ja logid

| Tööriist | URL | Mida näeb |
|---|---|---|
| Grafana | http://localhost:3000 | Töölaud „Päkapiku Post – Taristu ülevaade“ (avaleht) |
| Prometheus | http://127.0.0.1:9090 | Targets (`/targets`), alertid (`/alerts`) |

**Töölaua sektsioonid:**
1. 🚦 Teenuste olek – app1, app2, Nginx, DB primary/replica ÜLEVAL/MAAS, replika viivitus
2. 🌐 Liiklus – päringud/s nodi kaupa (Round-Robin), HTTP staatuskoodid Nginx logidest, p95 latentsus, aktiivsed ühendused
3. 🗄️ Andmebaas – uued soovid, tehingud/s, ühendused, replika fallback
4. 🖥️ Ressursid – konteinerite CPU % ja RAM (cAdvisor)
5. 📜 Logid – vead kõigist konteineritest, Nginx access log (kes vastas), rakenduse logid, DB + varundus

**Logid Lokis (Grafana → Explore → Loki) näidispäringud:**
```logql
{service="nginx"} | json | status >= 500
{service=~"app1|app2", level="ERROR"}
{service="backup"} |= "[backup]"
sum by (service) (count_over_time({service=~".+"} |~ "(?i)error" [5m]))
```

**Alertid** (`monitoring/prometheus/alerts.yml`): AppServerDown, AllAppServersDown, DatabaseDown, ReplicationLagHigh, High5xxRate, ContainerHighMemory. Teavituste saatmiseks (e-post/Slack/Discord) lisa Grafana → Alerting → Contact points.

**Logide säilitus:** Loki 7 päeva; Dockeri json-file 3×10 MB konteineri kohta; Prometheus 15 päeva.

## 10. Uuendamine ja skaleerimine

```bash
git pull
docker compose build app
docker compose up -d --no-deps app1      # rolling update: üks korraga
sleep 10 && docker compose up -d --no-deps app2
```
Teenus ei katke, sest Nginx suunab uuendamise ajal liikluse teisele nodile.

Image versioonid on fikseeritud (`postgres:16-alpine`, `grafana:11.3.1` jne) – uuendamisel muuda versiooni `docker-compose.yml`-is ja testi enne toodangut.

## 11. Tõrkeotsing

| Sümptom | Põhjus / lahendus |
|---|---|
| `bind: address already in use` (80/443/3000) | Port on hõivatud → muuda `.env`: `HTTP_PORT=8080`, `HTTPS_PORT=8443`, `GRAFANA_PORT=3001` |
| 502 Bad Gateway | Mõlemad app'id maas: `docker compose ps`, `docker compose logs app1 app2` |
| App „unhealthy“ | DB pole kättesaadav: `docker compose logs db-primary`; kontrolli `.env` paroole |
| `password authentication failed` | Parool muudeti pärast esimest käivitust → vt p 3 hoiatust |
| Replika restardib pidevalt | `docker compose logs db-replica`; kui WAL puudub → ehita replika uuesti (p 8) |
| Grafanas „No data“ | Prometheus → `/targets` – kas kõik UP? Ajavahemik „Last 15 minutes“? |
| Konteinerite CPU/RAM graafik tühi | cAdvisor Docker Desktopis piiratud – kasuta Linuxit/VM-i |
| Loki logid puuduvad | `docker compose logs promtail`; Promtail vajab `/var/run/docker.sock` ligipääsu |
| Brauser: NET::ERR_CERT_AUTHORITY_INVALID | Self-signed sertifikaat – oodatav; vali „Proceed“ või impordi `fullchain.pem` usaldatuks |
| Skriptid: `Permission denied` | `chmod +x scripts/*.sh` |
