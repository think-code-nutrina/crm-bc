// salespeople (entity 11): every salesperson, read whole; the email is what matches a member.
page 80146 "Magic CRM API Salespeople"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'salesperson';
    EntitySetName = 'salespeople';
    SourceTable = "Salesperson/Purchaser";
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
                field(email; Rec."E-Mail")
                {
                }
                field(jobTitle; Rec."Job Title")
                {
                }
                field(blocked; Rec.Blocked)
                {
                }
            }
        }
    }
}
