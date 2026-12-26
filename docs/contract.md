# The contract, version 1.0

The contract is the route's OData metadata, as the Magic CRM API serves it at
`/api/magicCrm/sync/v1.0/$metadata`: [`contract/metadata-v1.0.xml`](../contract/metadata-v1.0.xml)
(CSDL 4.0) and the same in OData's JSON form, [`contract/metadata-v1.0.json`](../contract/metadata-v1.0.json).
It gives every entity set, field, type and key, and any OData client reads it. This page says what
the metadata cannot: why Magic CRM reads each field, what each set serves, and how it is read. The
build holds the pages to the metadata (`scripts/contract.mjs`) and this page to both
(`scripts/contract-md.mjs`): every set and field, and no other. The metadata also lists the sets
Business Central adds to every API route (`companies`, `subscriptions`, `entityDefinitions` and the like),
which are not the contract's.

The read API Magic CRM calls in a customer's Business Central, and the records the Magic CRM Sync extension sends: the same fields, by either transport. Magic CRM PRD 0045. A published version never changes: an additive change is 1.1, a breaking one 2.0, served beside v1.0.

Route: `/api/{publisher}/{group}/v1.0/companies({companyId})/{entitySet}`, with publisher `magicCrm`, group `sync` and version `v1.0`.

Types are OData's (`Edm.` left out); an *(enum)* is one of Business Central's, whose members the
metadata lists. A field marked *(API only)* is served by the Magic CRM API
pages and not sent by the Magic CRM Sync extension.

## Contents

| Entity set | Business Central table | What is served | Cursor |
| --- | --- | --- | --- |
| [`customers`](#customers) | Customer | every customer | systemRowVersion |
| [`contacts`](#contacts) | Contact | the people of customers, and their companies' contacts | systemRowVersion |
| [`items`](#items) | Item | the items Magic CRM Scope Setup's item filter allows | systemRowVersion |
| [`salesOrders`](#salesorders) | Sales Header | every order | systemRowVersion |
| [`salesOrderLines`](#salesorderlines) | Sales Line | lines of orders | systemRowVersion |
| [`salesQuotes`](#salesquotes) | Sales Header | every quote | none: swept |
| [`itemLedgerEntries`](#itemledgerentries) | Item Ledger Entry | sales entries only (entry type Sale) | entryNumber |
| [`openCustomerEntries`](#opencustomerentries) | Cust. Ledger Entry | open entries only | entryNumber |
| [`dimensions`](#dimensions) | Dimension | every dimension | none: read whole |
| [`customerDimensions`](#customerdimensions) | Default Dimension | customers' default dimensions only | none: read whole, for the codes asked |
| [`salespeople`](#salespeople) | Salesperson/Purchaser | every salesperson | none: read whole |
| [`companyInformation`](#companyinformation) | Company Information | the company | none: read whole |
| [`syncInfo`](#syncinfo) | - | what the implementation serves | - |

## Conventions

- **pages**: Read-only API pages (PageType = API, Editable = false, DataAccessIntent = ReadOnly, ODataKeyFields = SystemId). Field names are Business Central API v2.0's. An enum's value is its name with a character a name cannot hold written \_xHHHH\_ (a space is \_x0020\_).
- **bound**: Every cursored page stops below Database.MinimumActiveRowVersion(), read committed, so a cursor never passes a row of a transaction still open. A page can come back short while one is: that means read to the end for now.
- **scope**: What a page serves is decided in Business Central (Magic CRM Scope Setup, and the pages themselves). A client's $filter narrows it and can never widen it.
- **queries**: A cursored read: $filter=\<cursor\> gt N&$orderby=\<cursor\>&$top=P. A sweep: $select=id, with server-driven paging (@odata.nextLink). $expand only where an entity lists it.
- **etag**: Magic CRM keeps W/"\<systemRowVersion\>" as a record's etag, whichever transport read it; the Magic CRM Sync extension sends it as @odata.etag.
- **API only**: A field marked *(API only)* is served by the API and not sent by the Magic CRM Sync extension, whose records carry @odata.etag instead of systemRowVersion.

## Cursors

| Read | Cursor |
| --- | --- |
| `customer` | systemRowVersion of customers |
| `contact` | systemRowVersion of contacts |
| `item` | rv:\<items' systemRowVersion\>. A cursor that also carries ;ile:\<n\>, from before items lost their stock, is read by its rv part |
| `order` | h:\<salesOrders' systemRowVersion\>;l:\<salesOrderLines' systemRowVersion\>. After the orders whose header changed, the orders of the lines past l. A first read starts l at the newest line |
| `ledger` | entryNumber of itemLedgerEntries; the window read adds postingDate ge \<date\> |
| `customer_entry` | entryNumber of openCustomerEntries, from the start every pass |

## Calling it

Every request is a GET; nothing here writes. These are the requests Magic CRM sends, with every
argument it uses: OData's system query options, which the metadata says each set allows. Any other
OData option the metadata allows works too (`$count`, other `$filter`s), but Magic CRM does not use
it, so nothing here promises it.

```sh
# A token as in docs/api.md section 6 (Entra client credentials; on-premises, a web service access key)
BASE=https://api.businesscentral.dynamics.com/v2.0/$TENANT/$ENV/api/magicCrm/sync/v1.0
curl -s -H "Authorization: Bearer $TOKEN" "$BASE/companies"    # the companies, with their ids
C="$BASE/companies(<company id>)"
H=(-H "Authorization: Bearer $TOKEN" -H 'Accept: application/json' -H 'Prefer: odata.maxpagesize=1000')
curl -s "${H[@]}" "$BASE/\$metadata"                            # the contract, as served
```

- **`-G` and `--data-urlencode`** put each option in the query string, encoded: `$filter=id eq 1`
  goes out as `%24filter=id%20eq%201`. An option holding a `'` goes in double quotes, its `$` escaped.
- **`$filter`** takes a field, `gt`, `ge` or `eq`, and a value: a number bare, a date bare
  (`2025-01-01`), a Guid bare, text in single quotes with a `'` doubled. Terms join with `and` and `or`.
- **`$orderby`** is a field, ascending, or a field and `desc`. A cursored read orders by its cursor,
  so the last record's cursor is where the next read starts.
- **`$top`** is how many records to return; Magic CRM asks for 200 (its `page_size`). A cursored read
  that returns fewer has reached the end for now (see Conventions, **bound**).
- **`$select=id`** returns only the key: a sweep, which lists every record to find those deleted.
  It is paged by the server: follow `@odata.nextLink` until there is none.
- **`$expand`** adds the records of a part inline, only where a set's section names one.
- **`Prefer: odata.maxpagesize=1000`** caps a page that has no `$top`; past it the answer carries
  `@odata.nextLink`, followed with the same headers.

## customers

A customer is a company in Magic CRM: what deals, quotes, notes and tasks hang off.

- **Table**: Customer
- **Served**: every customer
- **Cursor**: systemRowVersion

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | shown on the company; ties sales and open entries to it |
| `displayName` | String | the name; matching by name when there is no tax id |
| `taxRegistrationNumber` | String | the tax id (CUI): matched first |
| `phoneNumber` | String | reaching the customer |
| `email` | String | reaching the customer |
| `website` | String | the company's site |
| `addressLine1` | String | the address |
| `city` | String | the address |
| `state` | String | the address (county) |
| `postalCode` | String | the address |
| `country` | String | the address |
| `blocked` | customerBlocked (enum) | warned on a quote |
| `creditLimit` | Decimal | beside the balance |
| `salespersonCode` | String | the company's owner |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

### customers / contactsInformation

`$expand=contactsInformation`: ties the customer to its company contact and its people.

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `contactId` | Guid | the contact |
| `contactNumber` | String | the contact's number |
| `contactType` | contactType (enum) | Company or Person |

**Requests** (see [Calling it](#calling-it)):

```sh
# changed since the cursor N (0 the first time), oldest first, with their contacts
curl -sG "${H[@]}" "$C/customers" \
  --data-urlencode '$filter=systemRowVersion gt 0' \
  --data-urlencode '$orderby=systemRowVersion' \
  --data-urlencode '$top=200' \
  --data-urlencode '$expand=contactsInformation'

# the ids of every customer, to find the deleted ones (follow @odata.nextLink)
curl -sG "${H[@]}" "$C/customers" \
  --data-urlencode '$select=id'
```

## contacts

The people a salesperson calls and emails.

- **Table**: Contact
- **Served**: the people of customers, and their companies' contacts
- **Cursor**: systemRowVersion

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | the contact's number |
| `type` | contactType (enum) | only a Person becomes a contact |
| `companyNumber` | String | which customer the person is under |
| `displayName` | String | the name |
| `jobTitle` | String | the person's role |
| `email` | String | reaching the person |
| `phoneNumber` | String | reaching the person |
| `mobilePhoneNumber` | String | reaching the person |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

**Requests** (see [Calling it](#calling-it)):

```sh
# changed since the cursor N (0 the first time), oldest first
curl -sG "${H[@]}" "$C/contacts" \
  --data-urlencode '$filter=systemRowVersion gt 0' \
  --data-urlencode '$orderby=systemRowVersion' \
  --data-urlencode '$top=200'

# the ids of every contact (follow @odata.nextLink)
curl -sG "${H[@]}" "$C/contacts" \
  --data-urlencode '$select=id'
```

## items

A quote sent to Business Central must name items it sells; the price list and the assistant read them.

- **Table**: Item
- **Served**: the items Magic CRM Scope Setup's item filter allows
- **Cursor**: systemRowVersion

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | the SKU |
| `displayName` | String | the description |
| `itemCategoryCode` | String | grouping on the sales dashboards |
| `baseUnitOfMeasureCode` | String | a quote line's unit |
| `unitPrice` | Decimal | the list price a quote starts from |
| `blocked` | Boolean | refused on a quote |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

**Requests** (see [Calling it](#calling-it)):

```sh
# changed since the cursor N (0 the first time), oldest first
curl -sG "${H[@]}" "$C/items" \
  --data-urlencode '$filter=systemRowVersion gt 0' \
  --data-urlencode '$orderby=systemRowVersion' \
  --data-urlencode '$top=200'

# the ids of every item (follow @odata.nextLink)
curl -sG "${H[@]}" "$C/items" \
  --data-urlencode '$select=id'
```

## salesOrders

Previous orders on a company's page.

- **Table**: Sales Header
- **Served**: every order
- **Cursor**: systemRowVersion

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | the order's number |
| `externalDocumentNumber` | String | the customer's reference |
| `customerId` | Guid | which company |
| `customerNumber` | String | which company |
| `customerName` | String | which company |
| `orderDate` | Date | when |
| `salespersonCode` | String | whose order |
| `currencyCode` | String | blank is the company's own |
| `status` | String | Draft, Released, In\_x0020\_Review or Open, as API v2.0 says |
| `totalAmountExcludingTax` | Decimal | the total |
| `totalTaxAmount` | Decimal | the tax |
| `totalAmountIncludingTax` | Decimal | the total with tax |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

### salesOrders / salesOrderLines

`$expand=salesOrderLines`: the order's lines.

The fields of [`salesOrderLines`](#salesorderlines).

**Requests** (see [Calling it](#calling-it)):

```sh
# orders whose header changed since the cursor H (0 the first time), oldest first, with their lines
curl -sG "${H[@]}" "$C/salesOrders" \
  --data-urlencode '$filter=systemRowVersion gt 0' \
  --data-urlencode '$orderby=systemRowVersion' \
  --data-urlencode '$top=200' \
  --data-urlencode '$expand=salesOrderLines'

# the orders a changed line belongs to, by id (a Guid, written bare), with their lines
curl -sG "${H[@]}" "$C/salesOrders" \
  --data-urlencode '$filter=id eq 6f1c2e5a-0000-0000-0000-000000000001 or id eq 6f1c2e5a-0000-0000-0000-000000000002' \
  --data-urlencode '$expand=salesOrderLines'

# the ids of every order (follow @odata.nextLink)
curl -sG "${H[@]}" "$C/salesOrders" \
  --data-urlencode '$select=id'
```

## salesOrderLines

Under an order, its lines. On their own, the orders whose lines changed: an edited line does not touch its header. One page serves both.

- **Table**: Sales Line
- **Served**: lines of orders
- **Cursor**: systemRowVersion

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `documentId` | Guid | the order the line is of *(API only)* |
| `sequence` | Int32 | the line number |
| `lineObjectNumber` | String | the SKU |
| `description` | String | the line's text |
| `unitOfMeasureCode` | String | the unit |
| `quantity` | Decimal | how many |
| `unitPrice` | Decimal | the price |
| `discountPercent` | Decimal | the discount |
| `netAmount` | Decimal | the line's amount |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |

**Requests** (see [Calling it](#calling-it)):

```sh
# the newest line: where a first read starts the line cursor L
curl -sG "${H[@]}" "$C/salesOrderLines" \
  --data-urlencode '$orderby=systemRowVersion desc' \
  --data-urlencode '$top=1'

# lines changed since the cursor L (the newest line's, the first time), oldest first; their orders are then read by id
curl -sG "${H[@]}" "$C/salesOrderLines" \
  --data-urlencode '$filter=systemRowVersion gt 0' \
  --data-urlencode '$orderby=systemRowVersion' \
  --data-urlencode '$top=200'
```

## salesQuotes

A quote approved in Magic CRM is created once; the sweep finds one deleted in Business Central.

- **Table**: Sales Header
- **Served**: every quote
- **Cursor**: none: swept

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | the quote's number |

**Requests** (see [Calling it](#calling-it)):

```sh
# the ids of every quote, to find the ones deleted or made into orders (follow @odata.nextLink)
curl -sG "${H[@]}" "$C/salesQuotes" \
  --data-urlencode '$select=id'
```

## itemLedgerEntries

Sales by month, product, customer, zone and salesperson, with margin.

- **Table**: Item Ledger Entry
- **Served**: sales entries only (entry type Sale)
- **Cursor**: entryNumber

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `entryNumber` | Int32 | the cursor |
| `postingDate` | Date | when |
| `documentType` | itemLedgerDocumentType (enum) | a shipment or a return |
| `documentNumber` | String | which document |
| `itemNumber` | String | which product |
| `sourceNumber` | String | which customer |
| `quantity` | Decimal | how many |
| `salesAmountActual` | Decimal | the sales amount |
| `costAmountActual` | Decimal | the cost, for margin |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

**Requests** (see [Calling it](#calling-it)):

```sh
# sales entries after the cursor N (0 the first time), oldest first
curl -sG "${H[@]}" "$C/itemLedgerEntries" \
  --data-urlencode '$filter=entryNumber gt 0' \
  --data-urlencode '$orderby=entryNumber' \
  --data-urlencode '$top=200'

# the window read: the same, posted on or after a date
curl -sG "${H[@]}" "$C/itemLedgerEntries" \
  --data-urlencode '$filter=entryNumber gt 0 and postingDate ge 2025-01-01' \
  --data-urlencode '$orderby=entryNumber' \
  --data-urlencode '$top=200'
```

## openCustomerEntries

What a customer owes, what is overdue and since when.

- **Table**: Cust. Ledger Entry
- **Served**: open entries only
- **Cursor**: entryNumber

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `entryNumber` | Int32 | the cursor |
| `customerNumber` | String | whose entry |
| `documentType` | genJournalDocumentType (enum) | which document |
| `documentNumber` | String | which document |
| `description` | String | which invoice |
| `postingDate` | Date | when |
| `dueDate` | Date | overdue, and by how much |
| `currencyCode` | String | blank is the company's own |
| `amount` | Decimal | in its own currency |
| `remainingAmount` | Decimal | in its own currency |
| `remainingAmountLocal` | Decimal | in the company's currency: what adds up into the balance |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

**Requests** (see [Calling it](#calling-it)):

```sh
# open entries after the cursor N, oldest first; every pass starts N at 0
curl -sG "${H[@]}" "$C/openCustomerEntries" \
  --data-urlencode '$filter=entryNumber gt 0' \
  --data-urlencode '$orderby=entryNumber' \
  --data-urlencode '$top=200'
```

## dimensions

The list an admin picks from to mirror groupings (zones, segments) onto companies.

- **Table**: Dimension
- **Served**: every dimension
- **Cursor**: none: read whole

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `code` | String | the dimension |
| `displayName` | String | its name |

### dimensions / dimensionValues

`$expand=dimensionValues`: the dimension's values.

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key *(API only)* |
| `code` | String | the value |
| `displayName` | String | its name |

**Requests** (see [Calling it](#calling-it)):

```sh
# every dimension, with its values
curl -sG "${H[@]}" "$C/dimensions" \
  --data-urlencode '$expand=dimensionValues'
```

## customerDimensions

Each company's zone or segment.

- **Table**: Default Dimension
- **Served**: customers' default dimensions only
- **Cursor**: none: read whole, for the codes asked

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `parentId` | Guid | the customer |
| `dimensionCode` | String | which dimension |
| `dimensionValueCode` | String | its value |

**Requests** (see [Calling it](#calling-it)):

```sh
# customers' values of one dimension (the zone a company is in)
curl -sG "${H[@]}" "$C/customerDimensions" \
  --data-urlencode "\$filter=dimensionCode eq 'AREA'"

# customers' values of several dimensions; a code is quoted, a ' in it doubled
curl -sG "${H[@]}" "$C/customerDimensions" \
  --data-urlencode "\$filter=dimensionCode eq 'AREA' or dimensionCode eq 'CUSTOMERGROUP'"
```

## salespeople

A salesperson is a member in Magic CRM: a company's owner, a target's person.

- **Table**: Salesperson/Purchaser
- **Served**: every salesperson
- **Cursor**: none: read whole

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `code` | String | the code |
| `displayName` | String | the name |
| `email` | String | matched to a member |
| `jobTitle` | String | the role |
| `blocked` | Boolean | no longer selling |

**Requests** (see [Calling it](#calling-it)):

```sh
# every salesperson
curl -sG "${H[@]}" "$C/salespeople"
```

## companyInformation

The books' currency (General Ledger Setup's LCY Code): what every amount without a currency code is in.

- **Table**: Company Information
- **Served**: the company
- **Cursor**: none: read whole

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `currencyCode` | String | the books' currency |

**Requests** (see [Calling it](#calling-it)):

```sh
# the company
curl -sG "${H[@]}" "$C/companyInformation"
```

## syncInfo

Read before every run: which contract this implements, by whom, and what it serves.

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key *(API only)* |
| `contractVersion` | String | 1.0: a client refuses a major version it does not know |
| `implementation` | String | Magic CRM API, or a partner's name |
| `implementationVersion` | String | its version |
| `entities` | String | the entity sets this implementation serves, comma-separated (an API field holds no array); a read of one it does not serve is not asked for |
| `localCurrency` | String | the books' currency |
| `safeRowVersion` | Int64 | the bound a cursored read stops below, for a person checking |

**Requests** (see [Calling it](#calling-it)):

```sh
# what this implementation serves; read before every run
curl -sG "${H[@]}" "$C/syncInfo"
```
