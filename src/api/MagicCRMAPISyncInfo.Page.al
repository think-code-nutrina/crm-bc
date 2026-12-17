// syncInfo (PRD 0045, The info endpoint): read before every run. Which contract this implements, by
// whom, which entity sets it serves (comma-separated: an API field holds no array), the books'
// currency, and the bound a cursored read stops at, for a person checking. v1 has no canWrite: it
// only reads.
page 80148 "Magic CRM API Sync Info"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'syncInfo';
    EntitySetName = 'syncInfo';
    SourceTable = "Magic CRM Sync Info";
    ODataKeyFields = SystemId;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    DataAccessIntent = ReadOnly;
    Extensible = false;
    SourceTableTemporary = true;

    layout
    {
        area(Content)
        {
            repeater(Records)
            {
                field(id; Rec.SystemId)
                {
                }
                field(contractVersion; Rec."Contract Version")
                {
                }
                field(implementation; Rec.Implementation)
                {
                }
                field(implementationVersion; Rec."Implementation Version")
                {
                }
                field(entities; Rec.Entities)
                {
                }
                field(localCurrency; Rec."Local Currency")
                {
                }
                field(safeRowVersion; Rec."Safe Row Version")
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        GLSetup: Record "General Ledger Setup";
        Module: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(Module);
        Rec.Init();
        Rec."Contract Version" := ContractVersionTok;
        Rec.Implementation := CopyStr(Module.Name(), 1, MaxStrLen(Rec.Implementation));
        Rec."Implementation Version" := CopyStr(Format(Module.AppVersion()), 1, MaxStrLen(Rec."Implementation Version"));
        Rec.Entities := EntitiesTok;
        if GLSetup.Get() then
            Rec."Local Currency" := GLSetup."LCY Code";
        Rec."Safe Row Version" := Scope.SafeRowVersion();
        Rec.Insert();
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
        ContractVersionTok: Label '1.0', Locked = true;
        EntitiesTok: Label 'customers,contacts,items,itemStockMovements,salesOrders,salesOrderLines,salesQuotes,itemLedgerEntries,openCustomerEntries,dimensions,customerDimensions,salespeople,companyInformation', Locked = true;
}
