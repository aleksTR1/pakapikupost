# Projektiplaan ja tehniline spetsifikatsioon – Päkapiku Post

> 1. faasi (Tiim ja idee) ja 2. faasi (Plaan ja arhitektuur) esitluse alusmaterjal.
> Asenda `[Nimi]` meeskonnaliikmete nimedega.

## 1. Meeskond ja rollid

| Liige | Roll | Vastutus (kaitsel tutvustab) |
|---|---|---|
| [Nimi 1] | **Projektijuht / Scrum Master + Rakendusarendaja** | Ajakava, Kanban tahvel, Flask rakendus, DB skeem, kasutajajuhend |
| [Nimi 2] | **Võrgu- ja veebiinsener** | Nginx koormusjaotur, HTTPS/TLS, tõrkesiire, rate limit, koormustest |
| [Nimi 3] | **Andmebaasi administraator (DBA)** | PostgreSQL, replikatsioon, varundus + taastamine, HA plaan |
| [Nimi 4] | **DevOps / SRE (monitooring)** | Docker Compose, Prometheus, Loki, Grafana töölaud, alertid, admin juhend |

> 3-liikmelise tiimi korral liidetakse rollid 1 ja 4; 2-liikmelise korral: (1+2) ja (3+4).

## 2. Idee ja Elevator Pitch (1. faas, 10–15 min)

**Probleem.** Detsembris laekub jõuluvanale, lasteaedadele ja heategevusorganisatsioonidele (nt „Jõulusoovide puu“ kampaaniad) korraga tuhandeid soove. Paberil ja Exceli tabelites need kaovad, dubleeruvad ja kellelgi pole ülevaadet, milline soov on juba täidetud. Liiklus on ülimalt hooajaline: 11 kuud vaikust, siis mõne nädalaga tipp.

**Lahendus.** *Päkapiku Post* – lihtne veebirakendus, kus soovi saab sisestada 30 sekundiga ja vabatahtlikud („päkapikud“) märgivad soovi staatust `uus → töös → valmis`. Kõik andmed on ühes turvalises andmebaasis.

**Miks just see taristu.** Rakendus peab vastu pidama **jõulutipu koormusele** (koormusjaotur + mitu serverit), **ei tohi soove kaotada** (varundus + replikatsioon), peab olema **turvaline** (HTTPS, lapse andmed) ja administraator peab **kohe nägema**, kui midagi juhtub (monitooring).

**Sihtrühm.** Heategevusorganisatsioonid, lasteaiad, kohalikud omavalitsused, ettevõtete jõulukampaaniad.

**Väärtus.** 0 kadunud soovi, reaalajas ülevaade, skaleerub tipukoormusele, odav (avatud lähtekoodiga komponendid, käivitub ühe käsuga).

**Liftikõne (30 s):**
> „Igal detsembril laekub tuhandeid jõulusoove ja osa neist läheb paratamatult kaotsi. Päkapiku Post on veebiteenus, kus iga soov salvestub turvaliselt ja vabatahtlikud näevad reaalajas, mis on tehtud. Meie taristu on ehitatud jõulutipu jaoks: kaks serverit koormusjaoturi taga, krüpteeritud ühendus, automaatne varundus ja replikeeritud andmebaas – kui üks server kukub, ei märka kasutaja midagi.“

## 3. Ajakava

| Kuupäev | Etapp | Tulemus |
|---|---|---|
| 23.11–30.11 | **1. faas** – tiim, idee, rollid | Elevator pitch + slaidid; Git repo loodud |
| 30.11–02.12 | Sprint 1: põhi | docker-compose, Flask app + PostgreSQL, Nginx LB + HTTPS |
| **03.12** (kokkuleppel) | **2. faas** – plaan ja arhitektuur | See dokument, arhitektuuriskeem, HA plaan |
| 03.12–06.12 | Sprint 2: töökindlus | Varundus + taastamise test, replikatsioon, Prometheus/Loki/Grafana |
| 07.12–08.12 | Sprint 3: viimistlus | Juhendid, koormus- ja failover-testid, demo proov |
| 09.12 | Code freeze | Repo korrastus, `.env.example`, kontrollnimekiri |
| **≤ 10.12** | **3. faas** – MVP demo + üleandmine | Live-demo 20–30 min, juhendid, Git repo |

## 4. Töömetoodika: Kanban (Scrum-elementidega)

**Valik: Kanban** – põhjendus:
- lühike projekt (~2,5 nädalat) → täis-Scrumi rituaalid (planning, review, retro iga 2 nädala tagant) oleksid liiga rasked;
- tööd on erineva suuruse ja ootamatusega (infra-vead) → pidev voog sobib paremini kui fikseeritud sprindid;
- **WIP limiit** (max 2 ülesannet inimese kohta „Töös“) hoiab fookuse.

Scrumist laename: 3 lühikest „sprindi“ eesmärki (vt ajakava), **15-min daily** (Discord/Teams, E/K/R) ja ühe retro enne demot.

**Tahvel** (GitHub Projects): `Backlog → Valmis alustamiseks → Töös (WIP 2) → Review (PR) → Valmis`.
**Definition of Done:** kood on `main` harus PR + 1 review kaudu, `docker compose up` töötab puhtalt, juhend uuendatud.

## 5. AI ja agenttehnoloogiate kasutus

| Valdkond | Tööriist | Kuidas kasutame | Kontroll |
|---|---|---|---|
| Arendus | Claude / ChatGPT, GitHub Copilot | Dockerfile'ide, Nginx ja Prometheuse konfi mustandid, Flask boilerplate, SQL | Iga AI-genereeritud fail läbib PR review ja `docker compose up` testi |
| Agentne arendus | Claude Code / Copilot agent | Mitmefailised muudatused (nt uus monitooringu komponent), skriptide genereerimine, refaktoreerimine | Agent töötab eraldi harus, inimene vaatab diffi üle |
| Dokumentatsioon | LLM | Juhendite struktuur, eesti keele toimetamine, Mermaid skeemid | Juhendi järgi paigaldus puhtas VM-is |
| Testimine | LLM + skriptid | Koormus- ja failover-testide skriptid (`scripts/`) | Skriptid jooksutatakse enne demot |
| Haldus (AIOps) | Grafana alertid + LLM | Loki veateadete analüüs („selgita seda stack trace'i“), PromQL/LogQL päringute koostamine | Inimene teeb otsuse |
| CI/CD (plaan) | GitHub Actions | `docker compose config`, lint (hadolint, shellcheck), image build igal PR-il | Automaatne |

**Reeglid:** AI-le ei anta paroole/salasõnu; AI väljund on mustand, mitte lõpptulemus; iga liige peab oskama oma osa koodi kaitsel ise selgitada.

## 6. MVP skoop

**Sees (MUST):**
- Veebivorm soovi lisamiseks, nimekiri, staatuse muutmine, filtreerimine
- Nginx LB 2 rakendusserveriga, tõrkesiire
- HTTPS (self-signed, Let's Encrypt valmidus), HTTP→HTTPS
- PostgreSQL püsiva volume'iga
- Automaatne varundus + testitud taastamine
- Prometheus + Loki + Grafana töölaud reaalajas
- User Manual, Admin Manual, README, docker-compose

**Lisapunktid (SHOULD – tehtud):**
- Töötav Streaming Replication + read/write split + käsitsi failover skript
- Alert-reeglid, koormustesti ja failover-demo skriptid

**Väljas (WON'T – tulevik):**
- Kasutajakontod ja sisselogimine (päkapikkude rollid)
- Automaatne DB failover (Patroni), CI/CD pipeline, Kubernetes
- E-posti teavitused soovi staatuse muutumisel

## 7. Tehniline spetsifikatsioon

| Kiht / komponent | Tehnoloogia | Port (sise / välis) | Ülesanne |
|---|---|---|---|
| 1. Koormusjaotur | Nginx 1.27-alpine | **Välis: 80, 443** · sise 8080 | SSL/TLS termination, HTTP→HTTPS, Round-Robin 2 serveri vahel, `proxy_next_upstream` tõrkesiire, rate limit, JSON access log |
| 2. Rakendusserverid | Python 3.12, Flask 3, Gunicorn gthread (1×8), psycopg 3 pool | Sise: 6001 (app1), 6002 (app2) | Identsed konteinerid; kirjutused primaari, lugemised replikasse; `/health`, `/metrics`, JSON logid |
| 3. Andmebaas | PostgreSQL 16-alpine | Sise: 5432 | Tabel `wishes`; Docker named volume; väljastpoolt ligipääsmatu |
| 4. Varundus | busybox crond + `pg_dump` + gzip | – | Demol iga 5 min, toodangus 03:00; terviklikkuse kontroll; 7 päeva säilitus; `restore.sh` |
| 5. Kõrgkäideldavus | PostgreSQL Streaming Replication (Hot Standby) | Sise: 5432 (db-replica) | **Töötab**: lugemised replikast, käsitsi promote; kasvuplaan Patroni + etcd + HAProxy |
| 6. Logihaldus | Grafana Loki 3.4 + Promtail (Docker SD) | Sise: 3100 | Kõigi konteinerite stdout/stderr, Nginx JSON access/error log, 7 päeva säilitus |
| 7. Monitooring | Prometheus 2.55, cAdvisor, nginx-exporter, postgres-exporter ×2, Grafana 11.3 | **Välis: 3000** (Grafana) · 127.0.0.1:9090 | CPU/RAM, päringud/s nodi kaupa, staatuskoodid, latentsus, DB tehingud, replika viivitus, alertid |

**Andmemudel**
```sql
wishes(id SERIAL PK, child_name VARCHAR(80) NOT NULL, city VARCHAR(80),
       wish VARCHAR(500) NOT NULL, category VARCHAR(30), status ('uus'|'töös'|'valmis'),
       served_by VARCHAR(60), created_at TIMESTAMPTZ, updated_at TIMESTAMPTZ)
```

**Võrk:** üks Docker bridge võrk `172.20.0.0/16`; teenused leiavad teineteist nime järgi (Docker DNS).

**Mittefunktsionaalsed nõuded:** p95 vastuseaeg < 200 ms tavakoormusel; ühe rakendusserveri rike = 0 nähtavat viga; RPO ≤ 24 h (pg_dump) / sekundid (replika); RTO ≤ 5 min.

## 8. Arhitektuuriskeem

Vt [README.md → Arhitektuur](../README.md#️-arhitektuur) (Mermaid) ja [HA_PLAN.md](HA_PLAN.md) (kasvufaasi skeem).
