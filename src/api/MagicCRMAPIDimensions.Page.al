// dimensions (entity 9): every dimension and its values, read whole, for an admin to choose which
// to mirror onto companies (PRD 0039).
page 80143 "Magic CRM API Dimensions"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'dimension';
    EntitySetName = 'dimensions';
    SourceTable = Dimension;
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
                part(dimensionValues; "Magic CRM API Dimension Values")
                {
                    EntityName = 'dimensionValue';
                    EntitySetName = 'dimensionValues';
                    SubPageLink = "Dimension Code" = field(Code);
                }
            }
        }
    }
}
