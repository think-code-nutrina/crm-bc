# Magic CRM pentru Business Central

Extensia Business Central care sincronizează o companie cu [Magic CRM](https://magic-crm.ro). Codul
este public (licență MIT), ca un client și partenerul său Business Central să poată vedea exact ce
citește, ce scrie și unde trimite, și să construiască pe baza lui.

[English](README.md)

## Ce este astăzi: Magic CRM Sync (push)

**Magic CRM Sync** rulează în Business Central și face apeluri în afară. Nimic din Business Central
nu trebuie să fie accesibil din internet.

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
- Parola contului de sincronizare este păstrată în stocarea izolată a Business Central, ca
  `SecretText`.
- Nu publică niciun API și niciun serviciu web.

| Set de permisiuni | Pentru |
| --- | --- |
| **Magic CRM Sync** | utilizatorul cu care rulează coada de job-uri: citește ce citește sincronizarea, inserează și modifică ce scrie. Nu șterge nimic |
| **Magic CRM Admin** | cine configurează sincronizarea și apasă **Connect** pe **Magic CRM Setup**: singurul set care modifică configurarea |

Extensia nu poate fi depanată (debug) și sursa ei nu poate fi descărcată dintr-un Business Central în
care este instalată (`resourceExposurePolicy` în `app.json`, verificat de `scripts/policy.mjs`).
Sursa este publică; memoria unei sincronizări în curs, unde se află parola și tokenurile, nu este.

## Ce urmează: Magic CRM API (pull)

O a doua variantă, construită din aceeași sursă, **Magic CRM API**, pentru clienții care nu vor ca
Business Central să facă apeluri în afară. Publică pagini API doar de citire, sub
`/api/magicCrm/sync/v1.0/`, pe care le apelează Magic CRM, cu doar câmpurile de care are nevoie
sincronizarea. Nu conține niciun client HTTP, nicio intrare în coada de job-uri și nicio credențială
stocată, iar singurul său set de permisiuni este de citire. Cele două variante nu se instalează
niciodată împreună.

Contractul ei (fiecare entitate, câmp, filtru și modul de citire incrementală) este publicat cu
versiunile acestui depozit, astfel încât un partener poate construi și propria implementare.

## Compilare

Pe macOS sau Linux, cu `curl`, `unzip` și Node.js:

```sh
./compile.sh          # -> MagicCRMSync.app
```

Descarcă o singură dată, din surse publice, în `~/.cache/magic-crm-al`, compilatorul AL, runtime-ul
.NET de care are nevoie și pachetele de simboluri Microsoft pentru Business Central 26, apoi verifică
politica fișierului `.app` rezultat. Într-un container Business Central, `compile.ps1` folosește
compilatorul și simbolurile containerului.

## Cerințe

Business Central 26 sau mai nou, online sau on-premises.

## Versiuni

Fiecare versiune publicată pe GitHub conține fișierul `.app` din care a fost construită, cu eticheta
`sync-<versiune>` (iar, când apare API-ul, `api-<versiune>` și `contract-<versiune>`). O versiune de
contract publicată nu se mai schimbă.

## Raportarea unei vulnerabilități

Vezi [SECURITY.md](SECURITY.md).

## Licență

[MIT](LICENSE).
