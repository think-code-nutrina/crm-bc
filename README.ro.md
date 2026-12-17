# Magic CRM pentru Business Central

Extensia Business Central care sincronizează o companie cu [Magic CRM](https://magic-crm.ro). Codul
este public (licență MIT), ca un client și partenerul său Business Central să poată vedea exact ce
citește, ce scrie și unde trimite, și să construiască pe baza lui.

[English](README.md)

## Două extensii, o singură sursă

Din acest depozit se construiesc două variante. O companie o instalează pe una dintre ele, niciodată
pe amândouă (au aceleași ID-uri de obiecte, deci Business Central o refuză pe a doua).

| | **Magic CRM Sync** (push) | **Magic CRM API** (pull) |
| --- | --- | --- |
| Cine apelează | Business Central apelează Magic CRM | Magic CRM apelează Business Central |
| Surse | `src/core` + `src/push`, `push/app.json` | `src/core` + `src/api`, `api/app.json` |
| Conține | o sarcină în coada de job-uri, un client HTTP, parola contului de sincronizare (stocare izolată, `SecretText`) | pagini API doar de citire, sub `/api/magicCrm/sync/v1.0/` |
| Nu conține niciodată | o pagină API, un serviciu web | un client HTTP, o intrare în coada de job-uri, o credențială stocată, un serviciu web |
| Scrie în Business Central | da, ce îi transmite Magic CRM (clienți, contacte, articole, oferte) | nu: v1 doar citește |

Ce nu are voie să conțină fiecare variantă se verifică la fiecare compilare (`scripts/policy.mjs`),
deci este o proprietate a fișierului compilat, nu o setare.

### Ce citesc amândouă, și până unde

`src/core` conține ce au în comun:

- **Magic CRM Scope** decide ce iese din Business Central: contactele sunt doar persoanele clienților
  (persoanele furnizorilor și ale prospecților rămân); articolele sunt cele permise de **Magic CRM
  Scope** (pagina de configurare), ca un filtru făcut cu pagina de filtre a Business Central;
  comenzile sunt cele ale agenților de vânzări pe care îi numește, dacă numește vreunul. Gol înseamnă
  tot.
- Fiecare citire incrementală se oprește sub `Database.MinimumActiveRowVersion()`, cu citire
  confirmată (read committed), deci cursorul nu trece niciodată de un rând a cărui tranzacție este
  încă deschisă.
- **Magic CRM Records** scrie o înregistrare în JSON-ul folosit de API-ul v2.0 al Business Central,
  doar cu câmpurile pe care le citește Magic CRM.

### Contractul

[`contract/v1.json`](contract/v1.json) descrie fiecare set de entități, fiecare câmp și de ce îl
citește Magic CRM, domeniul și cursorul fiecărei entități, și `syncInfo`. `scripts/contract.mjs`
verifică ambele variante față de el: paginile API trebuie să servească exact câmpurile lui, iar
înregistrările trimise de Magic CRM Sync trebuie să le conțină exact și ele. Un partener poate
construi propria implementare a contractului.

### Magic CRM Sync (push)

- O intrare în coada de job-uri rulează la 15 minute, ca un utilizator cu setul de permisiuni
  **Magic CRM Sync**.
- Fiecare rulare întreabă Magic CRM ce este de făcut (un apel HTTPS către `app.magic-crm.ro`),
  citește acele înregistrări din companie și le raportează în același apel. Starea sincronizării
  (cursoare, legături, conflicte) este păstrată de Magic CRM; extensia nu păstrează nimic în afară
  de configurare.
- Când Magic CRM îi transmite o scriere (un client, un contact, un articol sau o ofertă de vânzare
  creată sau modificată în CRM), o face și raportează ce a făcut Business Central. O înregistrare
  modificată în ambele părți nu este suprascrisă: devine un conflict pe care îl rezolvă o persoană
  în Magic CRM.

### Magic CRM API (pull)

**Instalarea, crearea credențialelor și testarea (GO sau NO-GO): [docs/api.ro.md](docs/api.ro.md).**

Pagini API doar de citire (`Editable = false`, `DataAccessIntent = ReadOnly`), câte una pentru
fiecare set de entități, la `<bază>/api/magicCrm/sync/v1.0/companies(<id>)/<set>`, plus `syncInfo`,
care spune ce contract implementează și ce servește. Magic CRM se autentifică ca un utilizator cu
setul **Magic CRM API - Read**: cu o aplicație Entra (online) sau cu o cheie de acces la serviciile
web (on-premises).

| Set de permisiuni | Varianta | Pentru |
| --- | --- | --- |
| **Magic CRM Sync** | push | utilizatorul cu care rulează coada de job-uri: citește ce citește sincronizarea, inserează și modifică ce scrie. Nu șterge nimic |
| **Magic CRM Admin** | push | cine configurează sincronizarea și apasă **Connect** pe **Magic CRM Setup**: singurul set care modifică configurarea |
| **Magic CRM API - Read** | pull | utilizatorul cu care se autentifică Magic CRM: citește ce servesc paginile, nimic altceva |
| **Magic CRM Scope Edit** | ambele | cine decide ce citește Magic CRM (**Magic CRM Scope**) |

Niciuna dintre extensii nu poate fi depanată (debug) și sursa ei nu poate fi descărcată dintr-un
Business Central în care este instalată (`resourceExposurePolicy`, verificat de
`scripts/policy.mjs`). Sursa este publică; memoria unei sincronizări în curs, unde se află parola și
tokenurile, nu este.

## Compilare

Pe macOS sau Linux, cu `curl`, `unzip` și Node.js:

```sh
./compile.sh                   # -> MagicCRMSync.app și MagicCRMApi.app
node --test scripts/*.test.mjs tests/*.test.mjs # testele verificărilor
```

Verifică sursele (`scripts/policy.mjs`, `scripts/contract.mjs`), descarcă o singură dată, din surse
publice, în `~/.cache/magic-crm-al`, compilatorul AL, runtime-ul .NET de care are nevoie și
pachetele de simboluri Microsoft pentru Business Central 26, compilează fiecare variantă în `build/`,
apoi verifică politica fiecărui `.app`. Într-un container Business Central, `compile.ps1` le compilează
pe amândouă cu compilatorul și simbolurile containerului.

## Cerințe

Business Central 26 sau mai nou, online sau on-premises.

## Versiuni

O etichetă creează o versiune pe GitHub: `sync-<versiune>` conține `MagicCRMSync.app`,
`api-<versiune>` conține `MagicCRMApi.app`, `contract-<versiune>` conține contractul. Fiecare
etichetă trebuie să corespundă versiunii din sursa pe care o numește. O versiune de contract
publicată nu se mai schimbă.

## Raportarea unei vulnerabilități

Vezi [SECURITY.md](SECURITY.md).

## Licență

[MIT](LICENSE).
