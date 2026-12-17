// dimensionValues, under a dimension.
page 80144 "Magic CRM API Dimension Values"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'dimensionValue';
    EntitySetName = 'dimensionValues';
    SourceTable = "Dimension Value";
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
                field(code; Rec.Code)
                {
                }
                field(displayName; Rec.Name)
                {
                }
            }
        }
    }
}
