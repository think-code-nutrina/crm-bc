# Magic CRM for Business Central

The Business Central extension that syncs a company with [Magic CRM](https://magic-crm.ro). It is
open source (MIT) so that a customer and their Business Central partner can read exactly what it
reads, what it writes and where it sends it, and build on it.

[Română](README.ro.md)

## What it is today: Magic CRM Sync (push)

**Magic CRM Sync** runs inside Business Central and calls out. Nothing in Business Central has to be
reachable from the internet.

- A job queue entry runs every 15 minutes, as a user holding the **Magic CRM Sync** permission set.
- Each run asks Magic CRM what is due (one HTTPS call to `app.magic-crm.ro`), reads those records
  in this company, and reports them in the same call. Magic CRM keeps the sync's state (cursors,
  links, conflicts); the extension keeps none beyond its setup.
- When Magic CRM hands it a write (a customer, a contact, an item or a sales quote created or changed
  in the CRM), it makes it, and reports what Business Central did. A record changed on both sides
  is not overwritten: it becomes a conflict a person answers in Magic CRM.
- The sync account's password is kept in Business Central's isolated storage, as `SecretText`.
- It publishes no API and no web service.

| Permission set | For |
| --- | --- |
| **Magic CRM Sync** | the user the job queue runs as: reads what the sync reads, inserts and modifies what it writes. Nothing is deleted |
| **Magic CRM Admin** | whoever sets the sync up and presses **Connect** on **Magic CRM Setup**: the only set that changes the setup |

The extension can be neither debugged nor its source downloaded from a Business Central it is
installed on (`resourceExposurePolicy` in `app.json`, checked by `scripts/policy.mjs`). The source
is public; a running sync's memory, where the password and tokens are, is not.

## What is coming: Magic CRM API (pull)

A second build from this same source, **Magic CRM API**, for customers who want nothing in Business
Central calling out. It publishes read-only API pages under `/api/magicCrm/sync/v1.0/` that Magic
CRM calls, exposing only the fields the sync needs. It contains no HTTP client, no job queue entry
and no stored credential, and its only permission set reads. The two builds are never installed
together.

Its contract (every entity, field, filter and how to read incrementally) is published with this
repository's releases, so a partner can also build their own implementation of it.

## Building

On macOS or Linux, with `curl`, `unzip` and Node.js:

```sh
./compile.sh          # -> MagicCRMSync.app
```

It fetches the AL compiler, the .NET runtime it needs and Microsoft's symbol packages for Business
Central 26 from public sources, once, into `~/.cache/magic-crm-al`, then checks the policy of the
`.app` it built. Inside a Business Central container, `compile.ps1` uses the container's own
compiler and symbols.

```sh
node --test scripts/  # the policy check's tests
```

## Requirements

Business Central 26 or later, online or on-premises.

## Releases

Each release on GitHub carries the `.app` it was built from, tagged `sync-<version>` (and, once the
API ships, `api-<version>` and `contract-<version>`). A published contract version never changes.

## Reporting a vulnerability

See [SECURITY.md](SECURITY.md).

## Licence

[MIT](LICENSE).
