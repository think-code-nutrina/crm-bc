// customerDimensions (entity 10): each customer's value of a dimension - customers' default
// dimensions only, in the page. The client asks for the codes it mirrors (dimensionCode eq ...).
page 80145 "Magic CRM API Cust. Dimensions"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'customerDimension';
    EntitySetName = 'customerDimensions';
    SourceTable = "Default Dimension";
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
                field(parentId; ParentId)
                {
                }
                field(dimensionCode; Rec."Dimension Code")
                {
                }
                field(dimensionValueCode; Rec."Dimension Value Code")
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.FilterGroup(2);
        Rec.SetRange("Table ID", Database::Customer);
        Rec.FilterGroup(0);
    end;

    trigger OnAfterGetRecord()
    var
        Customer: Record Customer;
    begin
        Clear(ParentId);
        if Customer.Get(Rec."No.") then
            ParentId := Customer.SystemId;
    end;

    var
        ParentId: Guid;
}
