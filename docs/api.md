# Magic CRM API: install it and give Magic CRM access

For a Business Central administrator or partner. **Magic CRM API** is the extension that lets
Magic CRM read a company in Business Central without anything in Business Central calling out:
Magic CRM calls Business Central, on a schedule, through read-only API pages this extension adds.

[Română](api.ro.md) · [README](../README.md) · [the contract](../contract/v1.json)

## Contents

1. [What it is and what it reads](#1-what-it-is-and-what-it-reads)
2. [Before you start](#2-before-you-start)
3. [Install the extension](#3-install-the-extension)
4. [Choose what Magic CRM reads](#4-choose-what-magic-crm-reads)
5. [Create the credentials](#5-create-the-credentials)
6. [Check it yourself](#6-check-it-yourself)
7. [What to send Magic CRM](#7-what-to-send-magic-crm)
8. [Renew, revoke, remove](#8-renew-revoke-remove)
9. [When something goes wrong](#9-when-something-goes-wrong)

## 1. What it is and what it reads

- **Read-only API pages**, one per entity, at
  `<base>/api/magicCrm/sync/v1.0/companies(<id>)/<entity>`: customers (with their contacts),
  contacts, items, stock movements, sales orders and their lines, sales quotes (ids and numbers),
  sales item ledger entries, open customer ledger entries, dimensions, customers' default
  dimensions, salespeople, the company's currency, and `syncInfo`, which says what this
  implementation serves. Each page holds only the fields Magic CRM uses; every one, and why it is
  read, is in [`contract/v1.json`](../contract/v1.json).
- **Nothing else.** The extension contains no HTTP client, no job queue entry, no stored credential
  and no web service, and it writes nothing: every page is `Editable = false` and
  `DataAccessIntent = ReadOnly`. That is checked on every build, on the compiled `.app`
  (`scripts/policy.mjs`), not only promised here.
- **Who can read it** is decided in Business Central, by the permission set the caller holds:
  **Magic CRM API - Read**, which reads the tables those pages show. Version 1.0.0.0 of
  it is [not enough on its own](#permission-sets).

## 2. Before you start

| | |
| --- | --- |
| Business Central | 26 or later, online or on-premises |
| Not with Magic CRM Sync | the two extensions use the same object numbers, so a company runs one or the other. Moving from Magic CRM Sync to Magic CRM API is: uninstall Magic CRM Sync, install Magic CRM API |
| Who does it | someone who can install extensions in Business Central, and, for an Entra application, someone who can create an app registration and grant admin consent in the tenant's Microsoft Entra ID |
| On-premises | the Business Central server's API endpoint reachable from Magic CRM over HTTPS with a valid certificate, from Magic CRM's address only (Magic CRM gives you the address its calls come from). Online needs nothing opened |
| Test first | do all of this on a sandbox or test instance, connected to a test organization in Magic CRM, before production. Each environment gets credentials of its own |

## 3. Install the extension

The file is `MagicCRMApi.app`, from this repository's releases (tag `api-<version>`) or built with
`./compile.sh`.

### Online

1. **Extension Management** → **Manage** → **Upload Extension**.
2. Choose `MagicCRMApi.app`, *Deploy to* **Current version**, accept, **Deploy**.
3. **Manage** → **Deployment Status** says when it is installed; validation takes a few minutes.
   **Magic CRM API** then appears in Extension Management, by Nutrina.

There is nothing to configure: the extension makes no calls, so it needs no *Allow HttpClient
Requests*.

### On-premises

On the Business Central server, in the Business Central Administration Shell, as an administrator
(`BC` is the server instance's name):

```powershell
Publish-NAVApp -ServerInstance BC -Path .\MagicCRMApi.app -SkipVerification
Sync-NAVApp    -ServerInstance BC -Name "Magic CRM API" -Version 1.0.0.0
Install-NAVApp -ServerInstance BC -Name "Magic CRM API" -Version 1.0.0.0
```

`-SkipVerification` because the `.app` is not code-signed. The instance that serves the API must
have API services on (`ApiServicesEnabled = true`, then restart the instance); it can be a separate
instance that only integrations use.

A newer version is published, synced, then moved to with `Start-NAVAppDataUpgrade`.

## 4. Choose what Magic CRM reads

Search for **Magic CRM Scope**. Blank fields mean everything.

| Field | What it does |
| --- | --- |
| **Items** | **Choose items** opens Business Central's own filter page: for example only some item categories, or no blocked items. Only the items it allows are served |
| **Order salespeople** | a filter on the salesperson code, such as `ANA\|ION`. Only those salespeople's orders are served |

Contacts are always only the people of customers: vendors' and prospects' people are never served.

Changing these needs the **Magic CRM Scope Edit** permission set. A change applies from the next
read on; records already read stay in Magic CRM until a periodic check finds them gone.

## 5. Create the credentials

Magic CRM signs in as **an application of yours**, holding the [permission sets](#permission-sets)
below. The application and its secret belong to you: you renew it, and you can switch it off at any moment.

| Business Central | Use |
| --- | --- |
| Online | [A. A Microsoft Entra application](#a-a-microsoft-entra-application) (the only way: online takes no web service keys) |
| On-premises, set up for Entra | [A](#a-a-microsoft-entra-application), with [the on-premises note](#on-premises-with-entra) |
| On-premises, user name and password | [B. A web service access key](#b-a-web-service-access-key-on-premises-only) |

### A. A Microsoft Entra application

**In the Microsoft Entra admin center** (entra.microsoft.com), of the tenant Business Central runs
in:

1. **Identity** → **Applications** → **App registrations** → **New registration**.
   - Name: `Magic CRM - <company>` (one per environment, so production's can be revoked alone).
   - Supported account types: **Accounts in this organizational directory only**.
   - Redirect URI: none. **Register**.
2. On its **Overview**, note the **Application (client) ID** and the **Directory (tenant) ID**.
3. **Certificates & secrets** → **Client secrets** → **New client secret**. A description, and an
   expiry (12 months is a reasonable choice; write the date down). **Add**, then copy the
   **Value** at once: it is shown only now. (Not the *Secret ID*.)
4. **API permissions** → **Add a permission** → **Dynamics 365 Business Central** → **Application
   permissions** → **API.ReadWrite.All** → **Add permissions**. Then **Grant admin consent for
   <tenant>**, and check that the status turns green.

   *ReadWrite* is the only application permission Business Central offers. It lets the application
   reach Business Central's API at all; what it may do there is decided by the permission
   sets of step 6.

**In Business Central**, in the environment the API extension is installed in. A card exists only in
the environment it was made in: one made in a sandbox does nothing for production.

5. Search for **Microsoft Entra Applications** → **New**.
   - **Client ID**: the Application (client) ID of step 2. Not the *Object ID* beside it.
   - **Description**: `Magic CRM`.
   - **State**: leave **Disabled** for now: permission sets can only be changed while it is.
6. Under **User Permission Sets**, add the sets of [Permission sets](#permission-sets).
7. Online: **Grant Consent** on the card, and sign in as a tenant administrator.
8. **State** → **Enabled**.

#### Permission sets

| Set | *Company* | Why |
| --- | --- | --- |
| **Magic CRM API - Read** | the one Magic CRM connects to, or blank for every company | the API's pages and the tables they read. Always needed, whatever else is given: Microsoft's sets do not cover this extension's own table, so items, stock movements and orders would be refused |
| `LOGIN` | blank | what Business Central itself reads when it opens a company |

**Known limitation of version 1.0.0.0.** With **Magic CRM API - Read** alone, the application signs in
and lists the companies, but every page fails with *TableData 2000000006 Company Read* (seen on
Business Central online 29.1). `LOGIN`, Microsoft's *Login access*, contains that permission; whether
it is all that is missing is still being tested. It also gives some write access to Business
Central's own system tables.

**On a test environment with demo data only**, `D365 BASIC` and `D365 BUS FULL ACCESS` beside **Magic
CRM API - Read** are a quick way to rule permissions out. Do not do this in production: the API's
pages still only read, but whoever holds the application's secret could then change data through
Microsoft's standard API. `SUPER` cannot be given to an Entra application.

#### On-premises with Entra

The server instance that serves the API has to accept Microsoft Entra tokens for
service-to-service calls: it is set up for Entra authentication, with an app registration of its own
whose App ID URI it accepts as an audience. That setup is your partner's. Steps 1-8 are then the
same, except that in step 4 the permission is one that your Business Central's own app registration
exposes, and Magic CRM asks for a token with the scope `<that App ID URI>/.default`: send that App
ID URI too.

### B. A web service access key (on-premises only)

For an instance that signs users in with a user name and password (`NavUserPassword`).

1. **Users** → **New**. User name `CRMSYNC` (any name will do), no licence of a person.
2. **User Permission Sets**: the same [permission sets](#permission-sets).
3. **Web Service Access Key** → generate a key, with an expiry date. Copy it.

Magic CRM then signs in with Basic authentication: that user name and the key. Use it only over
HTTPS.

## 6. Check it yourself

**The go/no-go test** says in one run whether Magic CRM can use this API. With Node.js 24 or later,
from a copy of this repository:

```sh
cp tests/.env.example tests/.env    # fill in the address, the company and the credentials
node --env-file=tests/.env tests/go-no-go.mjs
```

With the credentials in 1Password, write them as `op://` references and run
`op run --env-file=tests/.env -- node tests/go-no-go.mjs` instead.

For every entity it checks that Business Central answers 200, returns some records, and pages through
them. It ends in **GO**, or in **NO-GO** with a `FAIL` line for each entity that did not pass. It only
reads, checks no values and prints no records. An entity with no records is a NO-GO, so run it on a
company that has some of each, orders, quotes and open invoices included. With one or two records
there is no second page, and the line says paging was not tested.

**By hand**, the same calls with `curl`.

With the Entra application of section 5 (online shown; on-premises, replace the base address and
the scope). `ENV` is the environment's name: `Production` is the usual one for real work, `Sandbox`
the usual one for a sandbox, unless it was given another. It is in the web client's address, after
the tenant id (`https://businesscentral.dynamics.com/<tenant id>/<environment>`), and in the Business
Central admin center.

```sh
TENANT=<tenant id>; CLIENT=<client id>; SECRET='<client secret>'; ENV=Production

TOKEN=$(curl -s https://login.microsoftonline.com/$TENANT/oauth2/v2.0/token \
  -d grant_type=client_credentials -d client_id=$CLIENT --data-urlencode client_secret="$SECRET" \
  -d scope=https://api.businesscentral.dynamics.com/.default | sed -E 's/.*"access_token":"([^"]+)".*/\1/')

BASE=https://api.businesscentral.dynamics.com/v2.0/$TENANT/$ENV/api/magicCrm/sync/v1.0
curl -s -H "Authorization: Bearer $TOKEN" $BASE/companies          # the companies, with their ids
curl -s -H "Authorization: Bearer $TOKEN" "$BASE/companies(<id>)/syncInfo"
curl -s -H "Authorization: Bearer $TOKEN" "$BASE/companies(<id>)/customers?\$top=3"
```

The first call proves the sign-in; only the second and third open a company, so they are the ones
that prove the permission sets. `syncInfo` answers with `contractVersion` `1.0`, `implementation` `Magic CRM API` and the entities
it serves. With a web service access key: `curl -u CRMSYNC:<key> https://<host>:<port>/<instance>/api/magicCrm/sync/v1.0/companies`.

**If the first call answers 401**, look at the token before anything else:

```sh
echo "${TOKEN:0:3}"    # eyJ; anything else is an error from Entra: run the token request without "| sed ..."
echo "$TOKEN" | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null; echo
```

`aud` must be `https://api.businesscentral.dynamics.com`, `tid` your tenant, and `roles` must contain
`API.ReadWrite.All`. Without `roles`, admin consent is missing: grant it, then ask for a new token. If
all three are right, the cause is the card in Business Central. A token lasts about an hour; treat it
as a password while it does.

## 7. What to send Magic CRM

| | Online | On-premises |
| --- | --- | --- |
| **Base address** | `https://api.businesscentral.dynamics.com/v2.0/<tenant id>/<environment>` | `https://<host>:<port>/<instance>`, for example `https://bc.example.ro:23048/BC_API` |
| **Company** | its name as Business Central lists it (or its id, from `/companies`) | the same |
| **Entra** | tenant id, client id, client secret, the secret's expiry date | the same, and the App ID URI ([above](#on-premises-with-entra)) |
| **or a key** | - | the user name and the web service access key, with its expiry date |

**Send the secret or key separately from the rest, through a channel that does not keep it**: a
one-time secret link, or read out on a call. Never in the same email as the tenant and client ids.
Magic CRM stores it encrypted and never shows it again, in the app or anywhere else.

## 8. Renew, revoke, remove

- **Renew a secret before it expires**: a new client secret (A, step 3), send it to Magic CRM as in
  section 7, and delete the old one once Magic CRM confirms the new one works. Until it is renewed,
  an expired secret stops the sync: put the date in your calendar.
- **Revoke access now**: in Business Central, **Microsoft Entra Applications** → the card →
  **State** **Disabled** (or delete the client secret in Entra). For a key: delete the key, or
  disable the user. Magic CRM's next call fails and its connection shows the error.
- **Remove the extension**: **Extension Management** → **Magic CRM API** → **Uninstall** (online), or
  `Uninstall-NAVApp` (on-premises). Its setup table (section 4) goes with it when its data is
  removed.

## 9. When something goes wrong

| What you see | What it is |
| --- | --- |
| `AADSTS7000215` / invalid client secret | the *Secret ID* was copied instead of the *Value*, or the secret expired |
| `AADSTS700016` / application not found | the client id is from another tenant, or the tenant id is wrong |
| `401`, `Authentication_InvalidCredentials`, *The server has rejected the client credentials* | the environment exists, but does not accept the application: no card on **Microsoft Entra Applications** in this environment, a card with another Client ID, or one still **Disabled**; or a token without `roles`, or expired ([check it](#6-check-it-yourself)) |
| `400`, *While opening company ... TableData 2000000006 Company Read* | the sign-in works, but `LOGIN` is missing ([Permission sets](#permission-sets)) |
| `403`, or *the current permissions prevented the action* naming another table | **Magic CRM API - Read** is missing, or given for another company |
| `404`, `NoEnvironment`, *Environment does not exist* | the environment's name in the base address is wrong |
| `404` on `/api/magicCrm/sync/v1.0/...` | the extension is not installed in that environment |
| a page answers with fewer records than expected | out of scope (section 4), or a transaction still open in Business Central: the page stops before it, and the rest comes on the next read |
