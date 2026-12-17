// What Magic CRM Scope lets leave Business Central, set by this company's admin (PRD 0045 D5): the
// items, as a filter built with Business Central's own filter page, and the salespeople whose orders
// go. Blank is everything. One row per company, like Magic CRM Setup. In core, so both builds read the
// same table; moving from one build to the other sets it again, since each app owns its copy.
// Rejected: a $filter kept in Magic CRM's connection settings (CRM-502's fallback), which would put the
// customer's data boundary in our database rather than theirs.
table 80101 "Magic CRM Scope Setup"
{
    Caption = 'Magic CRM Scope';
    DataClassification = SystemMetadata;
    DataPerCompany = true;

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key';
        }
        // A table view of Item (FilterPageBuilder.GetView), e.g. raw materials left out by their
        // inventory posting group. Blank: every item.
        field(2; "Item Filter"; Text[2048])
        {
            Caption = 'Item filter';
        }
        // A filter on Salesperson Code, e.g. PS01|PS02. Blank: every order.
        field(3; "Order Salespeople"; Text[250])
        {
            Caption = 'Orders of salespeople';
        }
    }

    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }
}
