# The contract, version 1.0

Generated from [`contract/v1.json`](../contract/v1.json) by `node scripts/contract-md.mjs --write`;
do not edit it by hand. The JSON is the source, and the build checks the pages against it.

The read API Magic CRM calls in a customer's Business Central, and the records the Magic CRM Sync extension sends: the same fields, by either transport. Magic CRM PRD 0045. A published version never changes: an additive change is 1.1, a breaking one 2.0, served beside v1.0.

Route: `/api/{publisher}/{group}/v1.0/companies({companyId})/{entitySet}`, with publisher `magicCrm`, group `sync` and version `v1.0`.

Types are OData's (`Edm.` left out). A field marked *(API only)* is served by the Magic CRM API
pages and not sent by the Magic CRM Sync extension.

## Contents

| Entity set | Business Central table | What is served | Cursor |
| --- | --- | --- | --- |
| [`customers`](#customers) | Customer | every customer | systemRowVersion |
| [`contacts`](#contacts) | Contact | the people of customers, and their companies' contacts | systemRowVersion |
| [`items`](#items) | Item | the items Magic CRM Scope Setup's item filter allows | systemRowVersion |
| [`itemStockMovements`](#itemstockmovements) | Item Ledger Entry | every entry type, of items in scope | entryNumber |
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
- **push**: A field marked "push": false is served by the API and not sent by the Magic CRM Sync extension, whose records carry @odata.etag instead of systemRowVersion.

## Cursors

| Read | Cursor |
| --- | --- |
| `customer` | systemRowVersion of customers |
| `contact` | systemRowVersion of contacts |
| `item` | rv:\<items' systemRowVersion\>;ile:\<itemStockMovements' entryNumber\>. After the items whose row changed, the items whose stock moved past ile are read again, each once. A first read starts ile at the newest movement |
| `order` | h:\<salesOrders' systemRowVersion\>;l:\<salesOrderLines' systemRowVersion\>. After the orders whose header changed, the orders of the lines past l. A first read starts l at the newest line |
| `ledger` | entryNumber of itemLedgerEntries; the window read adds postingDate ge \<date\> |
| `customer_entry` | entryNumber of openCustomerEntries, from the start every pass |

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
| `blocked` | String | warned on a quote |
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
| `contactType` | String | Company or Person |

## contacts

The people a salesperson calls and emails.

- **Table**: Contact
- **Served**: the people of customers, and their companies' contacts
- **Cursor**: systemRowVersion

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | the contact's number |
| `type` | String | only a Person becomes a contact |
| `companyNumber` | String | which customer the person is under |
| `displayName` | String | the name |
| `jobTitle` | String | the person's role |
| `email` | String | reaching the person |
| `phoneNumber` | String | reaching the person |
| `mobilePhoneNumber` | String | reaching the person |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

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
| `inventory` | Decimal | stock |
| `unitCost` | Decimal | the purchase cost |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

## itemStockMovements

inventory is a FlowField: a posting moves it without a new version of the item. This finds the items whose stock moved.

- **Table**: Item Ledger Entry
- **Served**: every entry type, of items in scope
- **Cursor**: entryNumber

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `entryNumber` | Int32 | the cursor |
| `itemNumber` | String | the item whose stock moved |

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

## salesQuotes

A quote approved in Magic CRM is created once; the sweep finds one deleted in Business Central.

- **Table**: Sales Header
- **Served**: every quote
- **Cursor**: none: swept

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the link |
| `number` | String | the quote's number |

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
| `documentType` | String | a shipment or a return |
| `documentNumber` | String | which document |
| `itemNumber` | String | which product |
| `sourceNumber` | String | which customer |
| `quantity` | Decimal | how many |
| `salesAmountActual` | Decimal | the sales amount |
| `costAmountActual` | Decimal | the cost, for margin |
| `systemRowVersion` | Int64 | the cursor; also the etag Magic CRM keeps, as W/"\<systemRowVersion\>" *(API only)* |
| `lastModifiedDateTime` | DateTimeOffset | how fresh the record is |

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
| `documentType` | String | which document |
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

## companyInformation

The books' currency (General Ledger Setup's LCY Code): what every amount without a currency code is in.

- **Table**: Company Information
- **Served**: the company
- **Cursor**: none: read whole

| Field | Type | Why Magic CRM reads it |
| --- | --- | --- |
| `id` | Guid | the OData key Business Central requires of an API page; Magic CRM does not read it here *(API only)* |
| `currencyCode` | String | the books' currency |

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
