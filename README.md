# Magic CRM for Business Central

The Business Central extension that syncs a company with [Magic CRM](https://magic-crm.ro). It is
open source (MIT) so that a customer and their Business Central partner can read exactly what it
reads, what it writes and where it sends it, and build on it.

## Two extensions, one source

Two builds come from this repository. A company installs one of them, never both (they share object
ids, so Business Central refuses the second).

| | **Magic CRM Sync** (push) | **Magic CRM API** (pull) |
| --- | --- | --- |
| Who calls | Business Central calls Magic CRM | Magic CRM calls Business Central |
| Sources | `src/core` + `src/push`, `push/app.json` | `src/core` + `src/api`, `api/app.json` |
| Contains | a job queue task, an HTTP client, the sync account's password (isolated storage, `SecretText`) | read-only API pages under `/api/magicCrm/sync/v1.0/` |
| Never contains | an API page, a web service | an HTTP client, a job queue entry, a stored credential, a web service |
| Writes to Business Central | yes, what Magic CRM hands it (customers, contacts, items, quotes) | no: v1 only reads |

What each build may not contain is checked on every build (`scripts/policy.mjs`), so it is a
property of the binary, not a setting.

### What both read, and up to where

`src/core` holds what both share:

- **Magic CRM Scope** decides what leaves Business Central: contacts are only the people of customers
  (vendors' and prospects' people stay); items are those **Magic CRM Scope** (the setup page) allows,
  as a filter built with Business Central's own filter page, and blank is every item; orders are all
  of them, whoever the salesperson.
- Every incremental read stops below `Database.MinimumActiveRowVersion()`, read committed, so its
  cursor never passes a row whose transaction is still open.
- **Magic CRM Records** writes a record in the JSON Business Central's API v2.0 uses, holding only the
  fields Magic CRM reads.

### The contract

The contract is the API's OData metadata, the standard description any OData client reads:
[`contract/metadata-v1.0.xml`](contract/metadata-v1.0.xml) (CSDL 4.0), and the same in OData's JSON
form, [`contract/metadata-v1.0.json`](contract/metadata-v1.0.json). It is what Business Central
serves at `/api/magicCrm/sync/v1.0/$metadata`, refreshed from one with `node tests/metadata.mjs`.
`scripts/contract.mjs` holds both builds to it: the API pages must serve exactly its sets and
fields, and the records Magic CRM Sync sends must hold the same fields. A partner can build their
own implementation of it. [`docs/contract.md`](docs/contract.md) says what the metadata cannot: why
Magic CRM reads each field, what each set serves, and how it is called, with a request for each.
It is written by hand, and `scripts/contract-md.mjs` checks that it names exactly the metadata's
sets, fields and types.

### Magic CRM Sync (push)

- A job queue entry runs every 15 minutes, as a user holding the **Magic CRM Sync** permission set.
- Each run asks Magic CRM what is due (one HTTPS call to `app.magic-crm.ro`), reads those records
  in this company, and reports them in the same call. Magic CRM keeps the sync's state (cursors,
  links, conflicts); the extension keeps none beyond its setup.
- When Magic CRM hands it a write (a customer, a contact, an item or a sales quote created or changed
  in the CRM), it makes it, and reports what Business Central did. A record changed on both sides
  is not overwritten: it becomes a conflict a person answers in Magic CRM.

### Magic CRM API (pull)

**Installing it, creating its credentials and testing it (GO or NO-GO): [docs/api.md](docs/api.md).**

Read-only API pages (`Editable = false`, `DataAccessIntent = ReadOnly`), one per entity set, at
`<base>/api/magicCrm/sync/v1.0/companies(<id>)/<entitySet>`, and `syncInfo`, which says which
contract it implements and what it serves. Magic CRM signs in as a user holding **Magic CRM API -
Read**: with an Entra application (online) or a web service access key (on-premises).

| Permission set | Build | For |
| --- | --- | --- |
| **Magic CRM Sync** | push | the user the job queue runs as: reads what the sync reads, inserts and modifies what it writes. Nothing is deleted |
| **Magic CRM Admin** | push | whoever sets the sync up and presses **Connect** on **Magic CRM Setup**: the only set that changes the setup |
| **Magic CRM API - Read** | pull | the user Magic CRM signs in as: reads what the pages serve, nothing else |
| **Magic CRM Scope Edit** | both | whoever decides what Magic CRM reads (**Magic CRM Scope**) |

Neither extension can be debugged nor its source downloaded from a Business Central it is installed
on (`resourceExposurePolicy`, checked by `scripts/policy.mjs`). The source is public; a running
sync's memory, where the password and tokens are, is not.

## Building

On macOS or Linux, with `curl`, `unzip` and Node.js:

```sh
./compile.sh                   # -> MagicCRMSync.app and MagicCRMApi.app
node --test scripts/*.test.mjs tests/*.test.mjs # the checks' own tests
```

It checks the sources (`scripts/policy.mjs`, `scripts/contract.mjs`), fetches the AL compiler, the
.NET runtime it needs and Microsoft's symbol packages for Business Central 26 from public sources,
once, into `~/.cache/magic-crm-al`, compiles each build in `build/`, then checks the policy of each
`.app`. Inside a Business Central container, `compile.ps1` compiles both with the container's own
compiler and symbols.

## Requirements

Business Central 26 or later, online or on-premises.

## Releases

A tag makes a release on GitHub: `sync-<version>` carries `MagicCRMSync.app`, `api-<version>`
carries `MagicCRMApi.app`, each zipped (GitHub refuses an `.app` as a release file), and
`contract-<version>` carries the contract. Each tag must match the version
in the source it names. A published contract version never changes.

## Reporting a vulnerability

See [SECURITY.md](SECURITY.md).

## Licence

[MIT](LICENSE).
