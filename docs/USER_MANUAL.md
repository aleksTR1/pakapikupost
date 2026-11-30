# Kasutajajuhend (User Manual) – Päkapiku Post 🎅

**Päkapiku Post** on veebirakendus, kus lapsed (ja suured) saavad saata jõuluvanale oma soovi ning päkapikud saavad soovide täitmist jälgida.

## 1. Rakenduse avamine

1. Ava brauseris **https://pakapikupost.local** (või **https://localhost**).
2. Esmakordsel avamisel võib brauser näidata hoiatust „Ühendus pole privaatne“. See on tingitud kooliprojekti omaloodud sertifikaadist – vali **Täpsemalt → Jätka** (*Advanced → Proceed*). Ühendus on sellegipoolest krüpteeritud (🔒 HTTPS).

## 2. Lehe ülevaade

| Ala | Kirjeldus |
|---|---|
| **Värviline riba üleval** | Näitab, milline server sinu päringule vastas: 🔵 *Sinine nodi (app1)* või 🔴 *Punane nodi (app2)*. Lehte värskendades vahetub see – nii jagatakse koormust kahe serveri vahel. |
| **✉️ Uus soov** (vasakul) | Vorm uue soovi saatmiseks |
| **Loendurid** (paremal üleval) | Soovide arv kokku ja staatuse kaupa; klõps filtreerib nimekirja |
| **Soovide tabel** | Viimased 100 soovi, uuemad eespool |

## 3. Soovi saatmine

1. Täida vorm:
   - **Nimi** * (kohustuslik, kuni 80 märki)
   - **Linn** (valikuline)
   - **Kategooria** – mänguasjad, raamatud, riided, sport, elamused, muu
   - **Soov** * (kohustuslik, kuni 500 märki)
2. Vajuta **„Saada päkapikkudele 🎁“**.
3. Ilmub roheline teade *„Soov #N salvestatud (Sinine/Punane nodi)“* ja soov on tabeli esimene rida.

Kui kohustuslik väli on tühi, ilmub punane teade – paranda ja saada uuesti.

## 4. Soovi staatuse muutmine (päkapikkudele)

Igal real on rippmenüü **uus / töös / valmis**. Vali uus staatus ja vajuta **OK**.

| Staatus | Tähendus |
|---|---|
| 🔵 uus | Soov on just saabunud |
| 🟠 töös | Päkapikud meisterdavad kingitust |
| 🟢 valmis | Kingitus on kotis! |

Tabeli all hallis kirjas on näha, milline server soovi viimati töötles.

## 5. Filtreerimine

Klõpsa loenduril **uus**, **töös** või **valmis** – tabelis kuvatakse ainult selle staatusega soovid. **kõik** näitab jälle kõiki.

## 6. Arendajatele: JSON API

| Päring | Vastus |
|---|---|
| `GET /api/wishes` | Viimased 100 soovi JSON-ina |
| `GET /api/info` | Milline nodi vastas, millise DB-ga ühendatud |
| `GET /health` | Teenuse tervis (200 = OK, 503 = DB pole kättesaadav) |

```bash
curl -k https://localhost/api/wishes
```

## 7. KKK

**Miks riba värv vahetub?** Süsteemis töötab kaks identset serverit ja koormusjaotur jagab päringud nende vahel. Kui üks server rikki läheb, töötab leht edasi teise peal – kasutaja seda ei märka.

**Kas mu andmed on turvalised?** Kogu liiklus on krüpteeritud (HTTPS), andmebaas pole internetist kättesaadav ja andmetest tehakse regulaarselt varukoopiaid.

**Leht ei avane / näitab viga?** Värskenda lehte. Kui probleem püsib, teavita administraatorit (vt [Admin Manual](ADMIN_MANUAL.md)).
