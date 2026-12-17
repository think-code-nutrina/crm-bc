# Magic CRM API: instalare și acces pentru Magic CRM

Pentru administratorul sau partenerul Business Central. **Magic CRM API** este extensia prin care
Magic CRM citește o companie din Business Central fără ca Business Central să facă vreun apel în
afară: Magic CRM apelează Business Central, periodic, prin paginile API doar de citire pe care le
adaugă această extensie.

[English](api.md) · [README](../README.ro.md) · [contractul](../contract/v1.json)

## Cuprins

1. [Ce este și ce citește](#1-ce-este-și-ce-citește)
2. [Înainte de a începe](#2-înainte-de-a-începe)
3. [Instalarea extensiei](#3-instalarea-extensiei)
4. [Ce citește Magic CRM](#4-ce-citește-magic-crm)
5. [Crearea credențialelor](#5-crearea-credențialelor)
6. [Verificarea](#6-verificarea)
7. [Ce trimiteți către Magic CRM](#7-ce-trimiteți-către-magic-crm)
8. [Reînnoire, revocare, dezinstalare](#8-reînnoire-revocare-dezinstalare)
9. [Când ceva nu merge](#9-când-ceva-nu-merge)

## 1. Ce este și ce citește

- **Pagini API doar de citire**, câte una pentru fiecare entitate, la
  `<bază>/api/magicCrm/sync/v1.0/companies(<id>)/<entitate>`: clienți (cu contactele lor), contacte,
  articole, mișcări de stoc, comenzi de vânzare și liniile lor, oferte de vânzare (id-uri și numere),
  intrări de registru articole de tip vânzare, intrări de registru clienți deschise, dimensiuni,
  dimensiunile implicite ale clienților, agenți de vânzări, moneda companiei, plus `syncInfo`, care
  spune ce servește această implementare. Fiecare pagină conține doar câmpurile folosite de Magic CRM;
  toate, și motivul pentru care este citit fiecare, sunt în [`contract/v1.json`](../contract/v1.json).
- **Nimic altceva.** Extensia nu conține niciun client HTTP, nicio intrare în coada de job-uri, nicio
  credențială stocată și niciun serviciu web, și nu scrie nimic: fiecare pagină are
  `Editable = false` și `DataAccessIntent = ReadOnly`. Acest lucru se verifică la fiecare compilare,
  pe fișierul `.app` (`scripts/policy.mjs`), nu doar se promite aici.
- **Cine o poate citi** decide Business Central, prin setul de permisiuni al apelantului:
  **Magic CRM API - Read**, care citește tabelele afișate de aceste pagini. În versiunea
  1.0.0.0, acesta [nu este suficient singur](#seturi-de-permisiuni).

## 2. Înainte de a începe

| | |
| --- | --- |
| Business Central | 26 sau mai nou, online sau on-premises |
| Nu împreună cu Magic CRM Sync | cele două extensii folosesc aceleași numere de obiecte, deci o companie o rulează pe una sau pe cealaltă. Trecerea de la Magic CRM Sync la Magic CRM API înseamnă: dezinstalați Magic CRM Sync, instalați Magic CRM API |
| Cine o face | cineva care poate instala extensii în Business Central și, pentru o aplicație Entra, cineva care poate crea o înregistrare de aplicație și acorda consimțământul de administrator în Microsoft Entra ID al tenantului |
| On-premises | punctul API al serverului Business Central accesibil din Magic CRM prin HTTPS, cu certificat valid, doar de la adresa Magic CRM (Magic CRM vă comunică adresa de la care vin apelurile). Online nu trebuie deschis nimic |
| Întâi testul | faceți toți pașii pe un sandbox sau o instanță de test, conectată la o organizație de test în Magic CRM, înainte de producție. Fiecare mediu are credențiale proprii |

## 3. Instalarea extensiei

Fișierul este `MagicCRMApi.app`, din versiunile publicate ale acestui depozit (eticheta
`api-<versiune>`) sau compilat cu `./compile.sh`.

### Online

1. **Extension Management** → **Manage** → **Upload Extension**.
2. Alegeți `MagicCRMApi.app`, *Deploy to* **Current version**, acceptați, **Deploy**.
3. **Manage** → **Deployment Status** arată când este instalată; validarea durează câteva minute.
   **Magic CRM API** apare apoi în Extension Management, de la Nutrina.

Nu este nimic de configurat: extensia nu face apeluri, deci nu are nevoie de *Allow HttpClient
Requests*.

### On-premises

Pe serverul Business Central, în Business Central Administration Shell, ca administrator (`BC` este
numele instanței):

```powershell
Publish-NAVApp -ServerInstance BC -Path .\MagicCRMApi.app -SkipVerification
Sync-NAVApp    -ServerInstance BC -Name "Magic CRM API" -Version 1.0.0.0
Install-NAVApp -ServerInstance BC -Name "Magic CRM API" -Version 1.0.0.0
```

`-SkipVerification` deoarece fișierul `.app` nu este semnat. Instanța care servește API-ul trebuie
să aibă serviciile API pornite (`ApiServicesEnabled = true`, apoi reporniți instanța); poate fi o
instanță separată, folosită doar de integrări.

O versiune nouă se publică, se sincronizează, apoi se trece la ea cu `Start-NAVAppDataUpgrade`.

## 4. Ce citește Magic CRM

Căutați **Magic CRM Scope**. Un câmp gol înseamnă tot.

| Câmp | Ce face |
| --- | --- |
| **Items** | **Choose items** deschide pagina de filtre a Business Central: de exemplu doar unele categorii de articole, sau fără articolele blocate. Se servesc doar articolele permise |
| **Order salespeople** | un filtru pe codul agentului de vânzări, de exemplu `ANA\|ION`. Se servesc doar comenzile acestor agenți |

Contactele sunt întotdeauna doar persoanele clienților: persoanele furnizorilor și ale prospecților
nu se servesc niciodată.

Modificarea acestor câmpuri cere setul de permisiuni **Magic CRM Scope Edit**. O modificare se aplică
de la următoarea citire; înregistrările deja citite rămân în Magic CRM până când o verificare
periodică le găsește dispărute.

## 5. Crearea credențialelor

Magic CRM se autentifică drept **o aplicație a dumneavoastră**, cu [seturile de
permisiuni](#seturi-de-permisiuni) de mai jos.
Aplicația și secretul ei vă aparțin: le reînnoiți și le puteți opri oricând.

| Business Central | Folosiți |
| --- | --- |
| Online | [A. O aplicație Microsoft Entra](#a-o-aplicație-microsoft-entra) (singura variantă: online nu acceptă chei de servicii web) |
| On-premises, configurat pentru Entra | [A](#a-o-aplicație-microsoft-entra), cu [nota pentru on-premises](#on-premises-cu-entra) |
| On-premises, utilizator și parolă | [B. O cheie de acces la serviciile web](#b-o-cheie-de-acces-la-serviciile-web-doar-on-premises) |

### A. O aplicație Microsoft Entra

**În Microsoft Entra admin center** (entra.microsoft.com), al tenantului în care rulează Business
Central:

1. **Identity** → **Applications** → **App registrations** → **New registration**.
   - Nume: `Magic CRM - <companie>` (câte una pe mediu, ca accesul producției să poată fi revocat
     separat).
   - Supported account types: **Accounts in this organizational directory only**.
   - Redirect URI: niciunul. **Register**.
2. Pe pagina **Overview**, notați **Application (client) ID** și **Directory (tenant) ID**.
3. **Certificates & secrets** → **Client secrets** → **New client secret**. O descriere și o dată de
   expirare (12 luni este o alegere rezonabilă; notați data). **Add**, apoi copiați imediat
   **Value**: este afișată doar acum. (Nu *Secret ID*.)
4. **API permissions** → **Add a permission** → **Dynamics 365 Business Central** → **Application
   permissions** → **API.ReadWrite.All** → **Add permissions**. Apoi **Grant admin consent for
   <tenant>** și verificați că starea devine verde.

   *ReadWrite* este singura permisiune de aplicație oferită de Business Central. Ea permite
   aplicației doar să ajungă la API-ul Business Central; ce are voie să facă acolo decid seturile
   de permisiuni de la pasul 6.

**În Business Central**, în mediul în care este instalată extensia API. O fișă există doar în mediul
în care a fost creată: una creată într-un sandbox nu are efect în producție.

5. Căutați **Microsoft Entra Applications** → **New**.
   - **Client ID**: Application (client) ID de la pasul 2. Nu *Object ID*, aflat lângă el.
   - **Description**: `Magic CRM`.
   - **State**: lăsați **Disabled** deocamdată: seturile de permisiuni se pot schimba doar atunci.
6. La **User Permission Sets**, adăugați seturile din [Seturi de permisiuni](#seturi-de-permisiuni).
7. Online: **Grant Consent** pe fișă, și autentificați-vă ca administrator al tenantului.
8. **State** → **Enabled**.

#### Seturi de permisiuni

| Set | *Company* | De ce |
| --- | --- | --- |
| **Magic CRM API - Read** | compania la care se conectează Magic CRM, sau gol pentru toate companiile | paginile API-ului și tabelele pe care le citesc. Este necesar întotdeauna, orice alt set s-ar da: seturile Microsoft nu acoperă tabelul propriu al acestei extensii, deci articolele, mișcările de stoc și comenzile ar fi refuzate |
| `LOGIN` | gol | ce citește chiar Business Central când deschide o companie |

**Limitare cunoscută a versiunii 1.0.0.0.** Doar cu **Magic CRM API - Read**, aplicația se
autentifică și afișează lista companiilor, dar fiecare pagină eșuează cu *TableData 2000000006
Company Read* (constatat pe Business Central online 29.1). `LOGIN`, setul *Login access* al
Microsoft, conține această permisiune; dacă este singura care lipsește este încă în curs de testare.
Setul dă și acces de scriere la unele tabele de sistem ale Business Central.

**Într-un mediu de test, doar cu date demonstrative**, `D365 BASIC` și `D365 BUS FULL ACCESS`, lângă
**Magic CRM API - Read**, sunt o cale rapidă de a exclude permisiunile drept cauză. Nu faceți asta în
producție: paginile API-ului tot doar citesc, dar cine deține secretul aplicației ar putea modifica
date prin API-ul standard al Microsoft. `SUPER` nu poate fi dat unei aplicații Entra.

#### On-premises cu Entra

Instanța care servește API-ul trebuie să accepte tokenuri Microsoft Entra pentru apeluri între
servicii: să fie configurată pentru autentificare Entra, cu o înregistrare de aplicație proprie al
cărei App ID URI îl acceptă ca audiență. Această configurare este a partenerului dumneavoastră.
Pașii 1-8 sunt apoi aceiași, cu excepția pasului 4, unde permisiunea este una expusă de
înregistrarea de aplicație a Business Central-ului dumneavoastră, iar Magic CRM cere un token cu
scope-ul `<acel App ID URI>/.default`: trimiteți și acel App ID URI.

### B. O cheie de acces la serviciile web (doar on-premises)

Pentru o instanță care autentifică utilizatorii cu nume și parolă (`NavUserPassword`).

1. **Users** → **New**. Numele de utilizator `CRMSYNC` (orice nume merge), fără licența unei persoane.
2. **User Permission Sets**: aceleași [seturi de permisiuni](#seturi-de-permisiuni).
3. **Web Service Access Key** → generați o cheie, cu dată de expirare. Copiați-o.

Magic CRM se autentifică apoi cu Basic authentication: acel nume de utilizator și cheia. Folosiți-o
doar prin HTTPS.

## 6. Verificarea

**Testul go/no-go** spune dintr-o singură rulare dacă Magic CRM poate folosi acest API. Cu Node.js 24
sau mai nou, dintr-o copie a acestui depozit:

```sh
cp tests/.env.example tests/.env    # completați adresa, compania și credențialele
node --env-file=tests/.env tests/go-no-go.mjs
```

Dacă credențialele sunt în 1Password, scrieți-le ca referințe `op://` și rulați în schimb
`op run --env-file=tests/.env -- node tests/go-no-go.mjs`.

Pentru fiecare entitate verifică dacă Business Central răspunde cu 200, returnează înregistrări și le
paginează. Se încheie cu **GO**, sau cu **NO-GO** și câte o linie `FAIL` pentru fiecare entitate care
nu a trecut. Doar citește, nu verifică valori și nu afișează înregistrări. O entitate fără
înregistrări înseamnă NO-GO, deci rulați-l pe o companie care are câte ceva din fiecare, inclusiv
comenzi, oferte și facturi deschise. Cu una sau două înregistrări nu există a doua pagină, iar linia
spune că paginarea nu a fost testată.

**Manual**, aceleași apeluri cu `curl`.

Cu aplicația Entra din secțiunea 5 (exemplu pentru online; on-premises, înlocuiți adresa de bază și
scope-ul). `ENV` este numele mediului: de obicei `Production` pentru lucrul real și `Sandbox` pentru
un sandbox, dacă nu i s-a dat alt nume. Apare în adresa clientului web, după tenant id
(`https://businesscentral.dynamics.com/<tenant id>/<mediu>`), și în Business Central admin center.

```sh
TENANT=<tenant id>; CLIENT=<client id>; SECRET='<client secret>'; ENV=Production

TOKEN=$(curl -s https://login.microsoftonline.com/$TENANT/oauth2/v2.0/token \
  -d grant_type=client_credentials -d client_id=$CLIENT --data-urlencode client_secret="$SECRET" \
  -d scope=https://api.businesscentral.dynamics.com/.default | sed -E 's/.*"access_token":"([^"]+)".*/\1/')

BASE=https://api.businesscentral.dynamics.com/v2.0/$TENANT/$ENV/api/magicCrm/sync/v1.0
curl -s -H "Authorization: Bearer $TOKEN" $BASE/companies          # companiile, cu id-urile lor
curl -s -H "Authorization: Bearer $TOKEN" "$BASE/companies(<id>)/syncInfo"
curl -s -H "Authorization: Bearer $TOKEN" "$BASE/companies(<id>)/customers?\$top=3"
```

Primul apel dovedește autentificarea; abia al doilea și al treilea deschid o companie, deci ele
dovedesc seturile de permisiuni. `syncInfo` răspunde cu `contractVersion` `1.0`, `implementation` `Magic CRM API` și entitățile pe care
le servește. Cu o cheie de acces: `curl -u CRMSYNC:<cheie> https://<host>:<port>/<instanță>/api/magicCrm/sync/v1.0/companies`.

**Dacă primul apel răspunde cu 401**, verificați întâi tokenul:

```sh
echo "${TOKEN:0:3}"    # eyJ; altceva este o eroare de la Entra: rulați cererea de token fără "| sed ..."
echo "$TOKEN" | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null; echo
```

`aud` trebuie să fie `https://api.businesscentral.dynamics.com`, `tid` tenantul dumneavoastră, iar
`roles` trebuie să conțină `API.ReadWrite.All`. Dacă `roles` lipsește, nu s-a acordat consimțământul de
administrator: acordați-l, apoi cereți un token nou. Dacă toate trei sunt corecte, cauza este fișa din
Business Central. Un token este valabil aproximativ o oră; în acest timp tratați-l ca pe o parolă.

## 7. Ce trimiteți către Magic CRM

| | Online | On-premises |
| --- | --- | --- |
| **Adresa de bază** | `https://api.businesscentral.dynamics.com/v2.0/<tenant id>/<mediu>` | `https://<host>:<port>/<instanță>`, de exemplu `https://bc.example.ro:23048/BC_API` |
| **Compania** | numele ei, așa cum îl afișează Business Central (sau id-ul, din `/companies`) | la fel |
| **Entra** | tenant id, client id, client secret, data de expirare a secretului | la fel, plus App ID URI ([mai sus](#on-premises-cu-entra)) |
| **sau o cheie** | - | numele de utilizator și cheia de acces, cu data ei de expirare |

**Trimiteți secretul sau cheia separat de restul, pe un canal care nu le păstrează**: un link de
secret de unică folosință, sau dictat într-un apel. Niciodată în același email cu tenant id și
client id. Magic CRM îl stochează criptat și nu îl mai afișează niciodată, nici în aplicație, nici
altundeva.

## 8. Reînnoire, revocare, dezinstalare

- **Reînnoiți secretul înainte să expire**: un client secret nou (A, pasul 3), trimis către Magic CRM
  ca în secțiunea 7; ștergeți-l pe cel vechi după ce Magic CRM confirmă că merge cel nou. Un secret
  expirat oprește sincronizarea până la reînnoire: treceți data în calendar.
- **Revocați accesul imediat**: în Business Central, **Microsoft Entra Applications** → fișa →
  **State** **Disabled** (sau ștergeți client secretul în Entra). Pentru o cheie: ștergeți cheia sau
  dezactivați utilizatorul. Următorul apel al Magic CRM eșuează, iar conexiunea afișează eroarea.
- **Dezinstalați extensia**: **Extension Management** → **Magic CRM API** → **Uninstall** (online),
  sau `Uninstall-NAVApp` (on-premises). Tabela de configurare (secțiunea 4) dispare odată cu datele
  extensiei.

## 9. Când ceva nu merge

| Ce vedeți | Ce este |
| --- | --- |
| `AADSTS7000215` / invalid client secret | s-a copiat *Secret ID* în loc de *Value*, sau secretul a expirat |
| `AADSTS700016` / application not found | client id-ul este din alt tenant, sau tenant id-ul este greșit |
| `401`, `Authentication_InvalidCredentials`, *The server has rejected the client credentials* | mediul există, dar nu acceptă aplicația: nu are fișă în **Microsoft Entra Applications** în acest mediu, fișa are alt Client ID sau este încă **Disabled**; ori tokenul nu are `roles` sau a expirat ([verificați-l](#6-verificarea)) |
| `400`, *While opening company ... TableData 2000000006 Company Read* | autentificarea merge, dar lipsește `LOGIN` ([Seturi de permisiuni](#seturi-de-permisiuni)) |
| `403`, sau *the current permissions prevented the action* cu numele altui tabel | lipsește **Magic CRM API - Read**, sau este dat pentru altă companie |
| `404`, `NoEnvironment`, *Environment does not exist* | numele mediului din adresa de bază este greșit |
| `404` la `/api/magicCrm/sync/v1.0/...` | extensia nu este instalată în acel mediu |
| o pagină răspunde cu mai puține înregistrări decât vă așteptați | sunt în afara domeniului (secțiunea 4), sau o tranzacție este încă deschisă în Business Central: pagina se oprește înaintea ei, iar restul vine la citirea următoare |
