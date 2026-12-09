# 🎅 Päkapiku Post – RS 10.0 Rakendusserverite lõpuprojekt

[![E2E test (docker compose)](https://github.com/aleksTR1/pakapikupost/actions/workflows/e2e.yml/badge.svg)](https://github.com/aleksTR1/pakapikupost/actions/workflows/e2e.yml)

Töökindel ja turvaline veebitaristu jõulusoovide rakendusele, mis on täielikult üles ehitatud **Docker Compose**'iga.
Kasutaja saadab veebivormi kaudu jõulusoovi, see salvestub PostgreSQL-i ning päkapikud märgivad soovi staatust (`uus → töös → valmis`).

| Nõue (juhend) | Lahendus selles repos | Staatus |
|---|---|---|
| Interaktiivne veebirakendus + DB | Flask 3 (Python 3.12) vormid, staatuse muutmine, JSON API | ✅ |
| Koormusjaotur ≥ 2 instantsi | Nginx 1.27 Round-Robin → `app1:6001` (Sinine) + `app2:6002` (Punane), automaatne tõrkesiire | ✅ |
| HTTPS | TLS 1.2/1.3, HTTP→HTTPS 301, HSTS; self-signed sert luuakse automaatselt (Let's Encrypt toetatud) | ✅ |
| Andmebaas | PostgreSQL 16, püsiv Docker volume, väljast ligipääsmatu | ✅ |
| Automaatne varundus | cron + `pg_dump` → `backups/*.sql.gz`, kontroll + 7 päeva säilitus, testitud taastamine | ✅ |
| HA / replikatsioon | **Reaalselt töötav** Streaming Replication (Hot Standby replika, lugemised replikast) + failover skript + kasvuplaan | ✅ ⭐ lisapunktid |
| Logid + monitooring | Prometheus + cAdvisor + exporterid, Loki + Promtail, Grafana töölaud + alert-reeglid | ✅ |
| Dokumentatsioon | [Kasutajajuhend](docs/USER_MANUAL.md), [Administraatori juhend](docs/ADMIN_MANUAL.md), [HA plaan](docs/HA_PLAN.md), [Projektiplaan](docs/PROJECT_PLAN.md), [Demo stsenaarium](docs/DEMO_SCRIPT.md) | ✅ |

---

## 🚀 Kiirkäivitus (3 käsku)

```bash
git clone <repo-url> pakapikupost && cd pakapikupost
cp .env.example .env            # muuda paroolid!
docker compose up -d --build
```

Oota ~30–60 s ja ava:

| Teenus | Aadress | Kasutaja |
|---|---|---|
| Veebirakendus | **https://localhost** (või https://pakapikupost.local) | – |
| Grafana töölaud | http://localhost:3000 | `admin` / `.env` → `GRAFANA_ADMIN_PASSWORD` |
| Prometheus | http://127.0.0.1:9090 (ainult hostist) | – |

> Brauser hoiatab self-signed sertifikaadi eest → *Advanced → Proceed*. Domeeninime jaoks lisa `/etc/hosts` faili rida `127.0.0.1 pakapikupost.local`.

Kontroll: `docker compose ps` – kõik teenused peavad olema `running` / `healthy`.
Täielik automaattest: `./scripts/e2e-test.sh` (HTTPS, LB, DB, replika, varundus, failover, monitooring – 30 kontrolli). Sama test jookseb GitHub Actionsis iga pushi järel.

---

## 🏗️ Arhitektuur

```mermaid
graph TD
    User((Kasutaja)) -->|HTTPS :443 TLS| LB[Nginx koormusjaotur<br/>SSL termination, Round-Robin]

    subgraph Docker_Network [Docker sisevõrk 172.20.0.0/16]
        LB -->|HTTP :6001| App1[app1 – Sinine nodi<br/>Flask + Gunicorn]
        LB -->|HTTP :6002| App2[app2 – Punane nodi<br/>Flask + Gunicorn]

        App1 -->|INSERT/UPDATE :5432| DB[(PostgreSQL 16<br/>PRIMARY)]
        App2 -->|INSERT/UPDATE :5432| DB
        App1 -.->|SELECT| DBR[(PostgreSQL 16<br/>REPLICA – Hot Standby)]
        App2 -.->|SELECT| DBR
        DB ==>|WAL Streaming Replication| DBR
        DB -->|cron + pg_dump| Backup[Varunduskonteiner<br/>./backups/*.sql.gz]

        subgraph Monitooring [Logi- ja monitooringukiht]
            Prom[Prometheus + alerts]
            Exp[cAdvisor, nginx-exporter,<br/>postgres-exporter ×2, app /metrics]
            Promtail[Promtail] --> Loki[Loki]
            Exp --> Prom
            Prom --> Grafana[Grafana töölaud]
            Loki --> Grafana
        end
    end

    LB -.->|JSON access log| Promtail
    App1 -.->|JSON logid| Promtail
    App2 -.->|JSON logid| Promtail
    DB -.->|logid| Promtail
    Admin((Administraator)) -->|:3000| Grafana
```

### Komponendid ja pordid

| # | Kiht | Konteiner | Tehnoloogia | Port (sise / välis) |
|---|---|---|---|---|
| 1 | Koormusjaotur | `lb-nginx` | nginx:1.27-alpine + openssl | 80, 443 **välis** · 8080 sise (stub_status) |
| 2 | Rakendus | `app1`, `app2` | Python 3.12, Flask 3, Gunicorn (gthread), psycopg 3 pool | 6001, 6002 sise |
| 3 | Andmebaas | `db-primary` | postgres:16-alpine (wal_level=replica) | 5432 sise |
| 4 | Replika | `db-replica` | postgres:16-alpine, pg_basebackup + Hot Standby | 5432 sise |
| 5 | Varundus | `db-backup` | postgres:16-alpine + busybox crond | – |
| 6 | Mõõdikud | `prometheus`, `cadvisor`, `nginx-exporter`, `pg-exporter-*` | Prometheus 2.55 | 9090 (ainult 127.0.0.1) |
| 7 | Logid | `loki`, `promtail` | Loki 3.4 + Promtail (Docker SD) | 3100 sise |
| 8 | Töölaud | `grafana` | Grafana 11.3, eelseadistatud datasource'id + dashboard | 3000 välis (admin) |

---

## 📁 Repositooriumi struktuur

```
.
├── docker-compose.yml            # kogu taristu
├── docker-compose.failover.yml   # override pärast DB failover'it
├── .env.example                  # seadistuse näidis (paroolid EI ole Gitis)
├── app/                          # Flask rakendus (Dockerfile, app.py, templates/)
├── nginx/                        # LB konfiguratsioon + automaatne TLS sert
├── db/                           # skeem, replikatsiooni init, replika entrypoint
├── backup/                       # backup.sh, restore.sh, cron entrypoint
├── monitoring/                   # prometheus, alerts, loki, promtail, grafana
├── scripts/                      # demo- ja haldusskriptid
├── backups/                      # varukoopiad (gitignore)
└── docs/                         # juhendid ja projektiplaan
```

## 🛠️ Kasulikud käsud

```bash
./scripts/e2e-test.sh                # KOGU demo automaattest (30 kontrolli)
./scripts/loadtest.sh                # koormustest (1000 päringut, ~150/s) – app1/app2 jaotus
./scripts/loadtest.sh 3000 20 0      # piiramatu kiirus – Nginxi ülekoormuskaitse (429)
./scripts/failover-demo.sh           # docker stop app1 → teenus töötab edasi → start
./scripts/backup-now.sh              # varundus kohe
./scripts/restore-test.sh            # varunduse + taastamise automaattest
./scripts/db-status.sh               # replikatsiooni olek
./scripts/db-promote-replica.sh      # käsitsi DB failover (vt HA plaan)
docker compose logs -f nginx app1 app2
```

## 🔐 Turvalisus

- Paroolid ainult `.env` failis (gitignore), repos on `.env.example`.
- Väljast on avatud ainult 80/443 (Nginx) ja 3000 (Grafana); DB, Prometheus, Loki on sisevõrgus.
- Rakendus jookseb mitte-root kasutajana; Nginx: TLS 1.2+, HSTS, turvapäised, `server_tokens off`, rate limit (429).
- `/metrics` on Nginxi kaudu blokeeritud, `stub_status` lubatud ainult sisevõrgust.

## 👥 Meeskond

Aleks Tagirov (projektijuht, rakendus) · Serhii Slesarchuk (Nginx, HTTPS) · Robert Lehtmann (andmebaas, varundus, HA) · Deniss Melnikov (DevOps, monitooring)


Vt [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md#1-meeskond-ja-rollid).
