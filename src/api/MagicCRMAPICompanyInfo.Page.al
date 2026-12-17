// companyInformation (entity 12): the books' currency, General Ledger Setup's LCY Code - what every
// amount without a currency code is in (CRM-285).
page 80147 "Magic CRM API Company Info"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'companyInformation';
    EntitySetName = 'companyInformation';
    SourceTable = "Company Information";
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
                field(currencyCode; CurrencyCode)
                {
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    var
        GLSetup: Record "General Ledger Setup";
    begin
        CurrencyCode := '';
        if GLSetup.Get() then
            CurrencyCode := GLSetup."LCY Code";
    end;

    var
        CurrencyCode: Code[10];
}
