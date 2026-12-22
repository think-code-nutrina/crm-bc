// Assigned to the user Magic CRM signs in as - the Entra application's user, or the user whose web
// service access key it holds (PRD 0045). Read only: every table the pages read and nothing else, so
// what Business Central lets this user see is exactly what the pages serve. Rejected: Business
// Central's D365 READ or the standard API's sets, which open every table to the key.
permissionset 80122 "Magic CRM API - Read"
{
    Assignable = true;
    Caption = 'Magic CRM API - Read';
    Permissions =
        tabledata "Magic CRM Scope Setup" = R,
        table "Magic CRM Scope Setup" = X,
        codeunit "Magic CRM Scope" = X,
        codeunit "Magic CRM Records" = X,
        // What Business Central reads as it opens a company, before any page runs: without it every
        // page fails with "TableData 2000000006 Company Read". Rejected: asking for Microsoft's LOGIN
        // beside this set, which holds that and the whole System Application - Basic, some of it
        // write access to Business Central's own tables.
        tabledata Company = R,
        tabledata Customer = R,
        tabledata Contact = R,
        tabledata "Contact Business Relation" = R,
        tabledata Item = R,
        tabledata "Item Ledger Entry" = R,
        tabledata "Value Entry" = R,
        tabledata "Sales Header" = R,
        tabledata "Sales Line" = R,
        tabledata "Cust. Ledger Entry" = R,
        tabledata "Detailed Cust. Ledg. Entry" = R,
        tabledata Dimension = R,
        tabledata "Dimension Value" = R,
        tabledata "Default Dimension" = R,
        tabledata "Salesperson/Purchaser" = R,
        tabledata "Company Information" = R,
        tabledata "General Ledger Setup" = R,
        // Execute on the tables themselves, not only read on their rows: a page over a table it may not
        // run fails with "Table 18 Customer Execute" before reading a row (seen on Business Central
        // online with this set alone, 2026-12-22).
        table Customer = X,
        table Contact = X,
        table "Contact Business Relation" = X,
        table Item = X,
        table "Item Ledger Entry" = X,
        table "Value Entry" = X,
        table "Sales Header" = X,
        table "Sales Line" = X,
        table "Cust. Ledger Entry" = X,
        table "Detailed Cust. Ledg. Entry" = X,
        table Dimension = X,
        table "Dimension Value" = X,
        table "Default Dimension" = X,
        table "Salesperson/Purchaser" = X,
        table "Company Information" = X,
        table "General Ledger Setup" = X,
        // Business Central's own code a table runs as its rows are read: a Sales Line works out its
        // captions through this codeunit, and orders and their lines failed without it.
        codeunit "Sales Line CaptionClass Mgmt" = X,
        page "Magic CRM API Customers" = X,
        page "Magic CRM API Contact Links" = X,
        page "Magic CRM API Contacts" = X,
        page "Magic CRM API Items" = X,
        page "Magic CRM API Stock Movements" = X,
        page "Magic CRM API Sales Orders" = X,
        page "Magic CRM API Order Lines" = X,
        page "Magic CRM API Sales Quotes" = X,
        page "Magic CRM API Ledger Entries" = X,
        page "Magic CRM API Open Entries" = X,
        page "Magic CRM API Dimensions" = X,
        page "Magic CRM API Dimension Values" = X,
        page "Magic CRM API Cust. Dimensions" = X,
        page "Magic CRM API Salespeople" = X,
        page "Magic CRM API Company Info" = X,
        page "Magic CRM API Sync Info" = X;
}
