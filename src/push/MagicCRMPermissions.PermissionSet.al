// Assigned to the user the job queue runs as. It only reads Magic CRM Setup: a run, or anyone with
// only this set, cannot point the sync at another address or turn it on (CRM-522). Changing the
// setup and Connect are in Magic CRM Admin. The records the sync moves (PRD 0035, Permissions,
// kept by PRD 0036):
// read what is read, insert and modify what is written. Nothing is deleted - a deletion over there
// is noticed by the daily id sweep, never made by the sync.
//
// The lines below are the tables the extension reads and writes itself. Validating a field runs
// Business Central's own code, which reads setup and lookup tables (posting groups, post codes,
// currencies, units) and writes a few of its own (the number series, a new customer's company
// contact, an item's unit of measure). Those are listed too as far as known; which others the test
// Business Central asks for is found by running it (PRD 0035, Still open). Sales Line and Item
// Ledger Entry are read for their versions too: an order whose lines changed, an item whose stock
// moved (PRD 0036 D5).
permissionset 80120 "Magic CRM Sync"
{
    Assignable = true;
    Caption = 'Magic CRM Sync';
    Permissions =
        tabledata "Magic CRM Setup" = R,
        table "Magic CRM Setup" = X,
        // What may leave (PRD 0045): read by the readers, changed only with Magic CRM Scope Edit.
        tabledata "Magic CRM Scope Setup" = R,
        table "Magic CRM Scope Setup" = X,
        codeunit "Magic CRM Scope" = X,
        codeunit "Magic CRM Sync" = X,
        codeunit "Magic CRM Install" = X,
        codeunit "Magic CRM Task" = X,
        codeunit "Magic CRM Records" = X,
        codeunit "Magic CRM Writes" = X,
        codeunit "Magic CRM Readers" = X,
        codeunit "Magic CRM Credential" = X,
        // What the sync reads and writes.
        tabledata Customer = RIM,
        tabledata Contact = RIM,
        tabledata "Contact Business Relation" = RIM,
        tabledata Item = RIM,
        tabledata "Sales Header" = RIM,
        tabledata "Sales Line" = RIM,
        tabledata "Item Ledger Entry" = R,
        // What customers owe (PRD 0038): the open entries, and the detailed entries their amounts sum.
        tabledata "Cust. Ledger Entry" = R,
        tabledata "Detailed Cust. Ledg. Entry" = R,
        tabledata Dimension = R,
        tabledata "Dimension Value" = R,
        tabledata "Default Dimension" = R,
        tabledata "Salesperson/Purchaser" = R,
        tabledata "Company Information" = R,
        tabledata "General Ledger Setup" = R,
        // What validation and the flow fields read or write along the way.
        tabledata "Value Entry" = R,
        tabledata "Item Unit of Measure" = RIM,
        tabledata "Unit of Measure" = R,
        tabledata "No. Series" = R,
        tabledata "No. Series Line" = RM,
        tabledata "Sales & Receivables Setup" = R,
        tabledata "Marketing Setup" = R,
        tabledata "Inventory Setup" = R,
        tabledata "Country/Region" = R,
        tabledata "Post Code" = R,
        tabledata Currency = R,
        tabledata "Currency Exchange Rate" = R,
        tabledata "Customer Posting Group" = R,
        tabledata "Gen. Business Posting Group" = R,
        tabledata "Gen. Product Posting Group" = R,
        tabledata "Inventory Posting Group" = R,
        tabledata "VAT Business Posting Group" = R,
        tabledata "VAT Product Posting Group" = R,
        tabledata "VAT Posting Setup" = R,
        tabledata "General Posting Setup" = R,
        tabledata "Item Category" = R,
        tabledata "Payment Terms" = R;
}
