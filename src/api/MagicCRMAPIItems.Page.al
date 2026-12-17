// items (entity 3): those Magic CRM Scope Setup's item filter allows. inventory is a FlowField: a
// posting moves it without a new version, which itemStockMovements finds. Cursor: systemRowVersion,
// bounded.
page 80136 "Magic CRM API Items"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'item';
    EntitySetName = 'items';
    SourceTable = Item;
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
                field(number; Rec."No.")
                {
                }
                field(displayName; Rec.Description)
                {
                }
                field(itemCategoryCode; Rec."Item Category Code")
                {
                }
                field(baseUnitOfMeasureCode; Rec."Base Unit of Measure")
                {
                }
                field(unitPrice; Rec."Unit Price")
                {
                }
                field(blocked; Rec.Blocked)
                {
                }
                field(inventory; Rec.Inventory)
                {
                }
                field(unitCost; Rec."Unit Cost")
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
        Rec.FilterGroup(0);
    end;

    // Out-of-scope records are stepped over (Magic CRM Scope): a client's $filter narrows what is left,
    // and can never widen it.
    trigger OnFindRecord(Which: Text): Boolean
    var
        Found: Boolean;
    begin
        Found := Rec.Find(Which);
        while Found and not Scope.ItemInScope(Rec) do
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
            if Scope.ItemInScope(Rec) then
                Moved += Step;
        end;
        exit(Moved);
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
}
