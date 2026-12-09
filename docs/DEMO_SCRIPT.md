# 3. faasi live-demo stsenaarium (20–30 min)

## Ettevalmistus (enne esitlust, ~10 min)

```bash
cd pakapikupost
docker compose up -d --build && sleep 45
docker compose ps                                  # kõik running/healthy
./scripts/loadtest.sh 300                           # soojendus, et graafikutel oleks andmeid
```
Ava ette 3 brauseri vahekaarti + terminal (suur font!):
1. https://pakapikupost.local
2. Grafana http://localhost:3000 → töölaud „Päkapiku Post – Taristu ülevaade“ (ajavahemik *Last 15 min*, refresh 5 s)
3. Prometheus http://127.0.0.1:9090/alerts

## Stsenaarium

| # | Aeg | Kes | Tegevus | Mida näidata/öelda |
|---|---|---|---|---|
| 0 | 2 min | Projektijuht | Sissejuhatus, arhitektuuriskeem (README Mermaid) | Probleem → lahendus → 3 taristu kihti |
| 1 | 4 min | Võrguinsener | **HTTPS + veeb.** Ava https://pakapikupost.local, klõpsa 🔒 → sertifikaat (CN, SAN, kehtivus). `curl -I http://localhost` → **301** HTTPS-ile. Lisa vormist uus soov. | TLS 1.3, HSTS, HTTP→HTTPS |
| 2 | 3 min | Võrguinsener | **Koormusjaotus.** Värskenda lehte paar korda – riba vahetub sinine/punane. Terminal: `./scripts/loadtest.sh 2000` → ~50/50 jaotus, kõik 200. Grafana: „Päringud sekundis nodi kaupa“. Seejärel `./scripts/loadtest.sh 3000 20 0` → osa vastuseid 429 = Nginxi ülekoormuskaitse (200 päringut/s IP kohta) | Round-Robin, 2 instantsi |
| 3 | 4 min | DBA | **Andmebaas.** `docker compose exec db-primary psql -U pakapikk -d pakapikupost -c "SELECT id, child_name, wish, served_by FROM wishes ORDER BY id DESC LIMIT 3;"` → äsja lisatud kirje on seal. `./scripts/db-status.sh` → replika `streaming`, kirjete arv sama mõlemas. | Kirje jõudis DB-sse + replikasse |
| 4 | 4 min | DBA | **Varundus.** `./scripts/backup-now.sh` → uus `.sql.gz` fail. `zcat backups/latest.sql.gz \| grep -A3 "COPY public.wishes"`. Seejärel `./scripts/restore-test.sh` → ✅ TEST OK | Automaatne cron + testitud taastamine |
| 5 | 5 min | DevOps | **Tõrkekindlus.** Grafana kõrvale. `docker stop app1` → värskenda veebi + lisa uus soov → töötab (punane riba). Grafanas app1 = **MAAS**, liiklus läheb app2-le, Prometheus `/alerts` → `AppServerDown` FIRING. `docker start app1` → taastub. (Kiirelt: `./scripts/failover-demo.sh`) | 0 katkestust kasutajale |
| 6 | 4 min | DevOps | **Monitooring + logid.** Grafanas: staatuskoodide graafik, CPU/RAM, Nginx access log (näha `upstream` IP-d), app logid. Ava https://pakapikupost.local/demo/error → 500 ilmub „Vead“ paneelile ja staatuskoodide graafikule. | Reaalajas logid ja graafikud |
| 7 | 2 min | DBA | *(boonus)* `docker stop db-replica` → leht töötab (lugemised fallback primaarile, graafik „fallback → primaar“). `docker start db-replica`. HA kasvuplaani skeem (Patroni). | HA plaan |
| 8 | 2 min | Projektijuht | Kokkuvõte: Kanban, AI kasutus, juhendid, Git repo | Küsimused |

## Varuplaan

- Kui midagi ei käivitu: `docker compose logs <teenus>`; viimane abinõu `docker compose down && docker compose up -d`.
- Hoia käepärast ekraanipildid Grafana töölauast ja testide väljundist.

## Kontrollnimekiri enne lõppesitlust

- [ ] Git repo korras, paroolid ei ole koodis, `.env.example` olemas
- [ ] `docker compose up -d --build` töötab puhtas masinas (testitud juhendi järgi)
- [ ] Veebileht töötab üle `https://`, HTTP suunab ümber
- [ ] Koormusjaoturi taga 2 rakendusserverit; `docker stop app1` → teenus töötab
- [ ] DB-sse kirjutatakse; automaatne varundus + `restore-test.sh` ✅
- [ ] Replikatsioon töötab (`db-status.sh`) + HA plaan dokumenteeritud
- [ ] Grafana näitab reaalajas graafikuid ja logisid
- [ ] User Manual ja Admin Manual repos (`docs/`)
- [ ] Iga liige teab oma osa ja oskab seda selgitada
