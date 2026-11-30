# Andmebaasi kõrgkäideldavuse ja skaleerimise plaan (HA / Replication)

## 1. Hetkeseis (MVP – reaalselt töötab)

```
              WAL stream (async)
 db-primary ─────────────────────▶ db-replica
 (read/write)                       (Hot Standby, read-only)
     ▲  INSERT/UPDATE                    ▲  SELECT
     └──────── app1, app2 ───────────────┘
              (fallback: kui replika maas → SELECT primaarist)
```

| Omadus | Lahendus |
|---|---|
| Replikatsioon | PostgreSQL 16 natiivne **Streaming Replication** (asünkroonne) |
| Replika loomine | `pg_basebackup -Xs -R` automaatselt esimesel käivitusel (`db/replica-entrypoint.sh`) |
| Lugemiste jaotus | Rakendus: kirjutused → primaar, lugemised → replika (*read/write split*) |
| Read-your-writes | Pärast salvestamist loetakse primaarist (`?fresh=1`) |
| Replika rike | Rakendus lülitub automaatselt primaarile (`app_db_read_fallback_total`) |
| Primaari rike | **Käsitsi failover** 1 käsuga: `scripts/db-promote-replica.sh` (RTO ≈ 1–2 min) |
| Jälgimine | Grafana: DB Primary/Replica UP, replika viivitus (s); alert `ReplicationLagHigh` > 30 s |
| Varundus | Igaöine (demol 5 min) `pg_dump` + 7 päeva säilitus + testitud taastamine |

**Praegused eesmärgid:** RPO (andmekadu) ≤ mõni sekund (replika) / ≤ 24 h (pg_dump); RTO (taastumisaeg) ≤ 5 min.

## 2. Riskid ja nende maandamine

| Risk | Mõju | Maandus MVP-s | Maandus kasvufaasis |
|---|---|---|---|
| Rakendusserver kukub | Pole – Nginx suunab teisele | ✅ 2 instantsi + `proxy_next_upstream` | N instantsi, autoscaling |
| Replika kukub | Lugemised aeglasemad | ✅ automaatne fallback primaarile | ≥ 2 replikat |
| Primaar kukub | Kirjutamine seisab | ⚠️ käsitsi promote (1 skript) | Patroni automaatne failover < 30 s |
| Andmete loogiline kahjustus (DROP, bug) | Replika kopeerib vea | ✅ pg_dump koopiad | + PITR (WAL arhiiv, pgBackRest) |
| Kogu host / ketas kaob | Kõik | ⚠️ `backups/` sama hosti peal | Koopiad S3-sse, mitu hosti / AZ-d |
| Split-brain (2 primaari) | Andmete lahknemine | Skript peatab vana primaari enne promote'i | Patroni + etcd konsensus, fencing |

## 3. Kasvuplaan (äri kasvades)

### Etapp 1 – „Väike äri“ (praegune MVP)
1 primaar + 1 Hot Standby replika, käsitsi failover, igaöine pg_dump.

### Etapp 2 – „Kasvav äri“ (~10× liiklus): ühendused ja PITR
- **PgBouncer** (transaction pooling) rakenduse ja DB vahele – tuhanded kliendiühendused → kümned DB ühendused.
- **pgBackRest** või **WAL-G**: pidev WAL arhiveerimine S3-sse → *Point-in-Time Recovery* (taastamine suvalisse sekundisse, RPO ≈ 0 loogiliste vigade korral).
- Teine replika (nt eraldi hostis) + replikatsioonipesad (`replication slots`), et replika ei jääks WAL-ist ilma.

### Etapp 3 – „Kriitiline teenus“: automaatne failover
```
                 ┌──────── etcd klaster (3 nodi) ────────┐
                 │   konsensus: kes on liider (primaar)   │
                 └───────▲───────────▲───────────▲────────┘
                         │           │           │
                  Patroni+PG1   Patroni+PG2   Patroni+PG3
                  (PRIMARY)     (replica)     (replica)
                         ▲           ▲           ▲
                 ┌───────┴───────────┴───────────┴───────┐
                 │  HAProxy  :5000 → primaar (write)      │
                 │           :5001 → replikad (read, RR)  │
                 └───────────────────▲────────────────────┘
                                 app1 … appN
```
- **Patroni** haldab PostgreSQL-i, **etcd** (3 nodi) otsustab liidri; primaari rikke korral edutatakse replika automaatselt **< 30 s**, vana primaar liitub tagasi replikana (`pg_rewind`).
- **HAProxy** kontrollib Patroni REST API-t (`/primary`, `/replica`) ja suunab kirjutused alati õigele nodile – rakenduse konfiguratsioon ei muutu.
- Alternatiiv: **Pgpool-II** (ühenduste koondamine + lugemiste jaotus + failover ühes tööriistas) või Kubernetes'es **CloudNativePG** operaator.
- Valikuliselt **sünkroonne replikatsioon** (`synchronous_commit=on`, `synchronous_standby_names='ANY 1 (*)'`) → RPO = 0, kuid kirjutamine veidi aeglasem.

### Etapp 4 – „Suur skaala“
- Mitu andmekeskust / AZ-d, replika teises regioonis (DR).
- Hallatud teenus (AWS RDS Multi-AZ / Aurora, Azure Flexible Server HA) või Citus horisontaalseks skaleerimiseks (sharding).

## 4. Käsitsi failover protseduur (praegu)

Eeldus: `db-primary` on rikkis ja seda ei õnnestu kiiresti taastada.

```bash
./scripts/db-promote-replica.sh
```
Skript:
1. peatab `db-primary` (split-brain vältimine);
2. käivitab replikas `SELECT pg_promote(wait => true);`;
3. kontrollib, et `pg_is_in_recovery() = false`;
4. taaskäivitab `app1`, `app2`, `backup` override failiga `docker-compose.failover.yml` (`DB_HOST=db-replica`).

Kontroll: veebis uue soovi lisamine töötab; Grafanas „DB Replica“ on ÜLEVAL ja tegutseb primaarina.

## 5. Vana primaari tagasitoomine (failback)

Lihtsaim ja kindlaim viis on rollid alla Compose vaikekonfiguratsiooni tagasi viia:
```bash
# 1. Värske varukoopia uuest primaarist (endisest replikast)
docker compose -f docker-compose.yml -f docker-compose.failover.yml exec backup backup.sh
# 2. Hooldusaken: kõik maha, vanad DB volume'id kustutada
docker compose -f docker-compose.yml -f docker-compose.failover.yml down
docker volume rm pakapikupost_pg_primary_data pakapikupost_pg_replica_data
# 3. Tavaline käivitus (uus primaar + uus replika klooniga)
docker compose up -d
# 4. Andmed tagasi
docker compose exec backup restore.sh latest.sql.gz
```
Etapis 3 (Patroni) toimub see automaatselt `pg_rewind`-iga ilma hooldusakna ja andmekaota.

## 6. Testimisplaan

| Test | Käsk | Oodatav tulemus |
|---|---|---|
| Replikatsioon töötab | `./scripts/db-status.sh` | `state=streaming`, kirjete arv võrdne |
| Andmed jõuavad replikasse | lisa soov veebis → `db-status.sh` | replika count kasvab < 1 s |
| Replika rike | `docker stop db-replica` → värskenda veebi | leht töötab; Grafanas fallback > 0, Replica MAAS |
| Replika taastub | `docker start db-replica` | järele jõudmine, viivitus → 0 |
| Primaari failover | `./scripts/db-promote-replica.sh` | uus kirje salvestub, RTO < 2 min |
| Varunduse taastamine | `./scripts/restore-test.sh` | `✅ TEST OK` |
