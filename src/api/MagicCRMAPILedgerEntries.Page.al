// itemLedgerEntries (entity 7): sales only - entry type Sale, in the page. Sales and cost amounts,
// for margin. Cursor: entryNumber, bounded; postingDate for the re-read window.
page 80141 "Magic CRM API Ledger Entries"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'itemLedgerEntry';
    EntitySetName = 'itemLedgerEntries';
    SourceTable = "Item Ledger Entry";
    ODataKeyFields = SystemId;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    DataAccessIntent = ReadOnly;
    Extensible = false;

    layout
    {
        area(Content)
        {
            repeater(Records)
            {
                field(id; Rec.SystemId)
                {
                }
                field(entryNumber; Rec."Entry No.")
                {
                }
                field(postingDate; Rec."Posting Date")
                {
                }
                field(documentType; Rec."Document Type")
                {
                }
                field(documentNumber; Rec."Document No.")
                {
                }
                field(itemNumber; Rec."Item No.")
                {
                }
                field(sourceNumber; Rec."Source No.")
                {
                }
                field(quantity; Rec.Quantity)
                {
                }
                field(salesAmountActual; Rec."Sales Amount (Actual)")
                {
                }
                field(costAmountActual; Rec."Cost Amount (Actual)")
                {
                }
                field(systemRowVersion; Rec.SystemRowVersion)
                {
                }
                field(lastModifiedDateTime; Rec.SystemModifiedAt)
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.ReadIsolation := IsolationLevel::ReadCommitted;
        Rec.FilterGroup(2);
        Rec.SetFilter(SystemRowVersion, Scope.BoundFilter());
        Rec.SetRange("Entry Type", Rec."Entry Type"::Sale);
        Rec.FilterGroup(0);
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
}
