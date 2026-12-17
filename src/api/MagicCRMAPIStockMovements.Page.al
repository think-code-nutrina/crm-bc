// itemStockMovements (entity 4): which item's stock moved, and nothing else - no quantity, no
// amount, no customer. Items in scope only. Cursor: entryNumber, bounded.
page 80137 "Magic CRM API Stock Movements"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'itemStockMovement';
    EntitySetName = 'itemStockMovements';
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
                field(itemNumber; Rec."Item No.")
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
        Rec.FilterGroup(0);
    end;

    // Out-of-scope records are stepped over (Magic CRM Scope): a client's $filter narrows what is left,
    // and can never widen it.
    trigger OnFindRecord(Which: Text): Boolean
    var
        Found: Boolean;
    begin
        Found := Rec.Find(Which);
        while Found and not Scope.ItemNumberInScope(Rec."Item No.") do
            Found := Rec.Next(Scope.StepFor(Which)) <> 0;
        exit(Found);
    end;

    trigger OnNextRecord(Steps: Integer): Integer
    var
        Moved: Integer;
        Step: Integer;
    begin
        if Steps = 0 then
            exit(0);
        Step := 1;
        if Steps < 0 then
            Step := -1;
        while Moved <> Steps do begin
            if Rec.Next(Step) = 0 then
                exit(Moved);
            if Scope.ItemNumberInScope(Rec."Item No.") then
                Moved += Step;
        end;
        exit(Moved);
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
}
