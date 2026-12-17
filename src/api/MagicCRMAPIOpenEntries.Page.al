// openCustomerEntries (entity 8): open entries only, in the page - a paid invoice never leaves.
// Amounts in the entry's currency and, remainingAmountLocal, in the company's. Cursor: entryNumber,
// bounded; read from the start every pass (a part payment leaves no version to follow).
page 80142 "Magic CRM API Open Entries"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'openCustomerEntry';
    EntitySetName = 'openCustomerEntries';
    SourceTable = "Cust. Ledger Entry";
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
                field(customerNumber; Rec."Customer No.")
                {
                }
                field(documentType; Rec."Document Type")
                {
                }
                field(documentNumber; Rec."Document No.")
                {
                }
                field(description; Rec.Description)
                {
                }
                field(postingDate; Rec."Posting Date")
                {
                }
                field(dueDate; Rec."Due Date")
                {
                }
                field(currencyCode; Rec."Currency Code")
                {
                }
                field(amount; Rec.Amount)
                {
                }
                field(remainingAmount; Rec."Remaining Amount")
                {
                }
                field(remainingAmountLocal; Rec."Remaining Amt. (LCY)")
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
        Rec.SetRange(Open, true);
        Rec.FilterGroup(0);
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
}
