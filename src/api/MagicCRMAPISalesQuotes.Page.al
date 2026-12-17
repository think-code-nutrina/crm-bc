// salesQuotes (entity 6): two fields of every quote, for the sweep that finds one deleted in
// Business Central. A quote's totals come back from the write that made it, not from a read.
page 80140 "Magic CRM API Sales Quotes"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'salesQuote';
    EntitySetName = 'salesQuotes';
    SourceTable = "Sales Header";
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
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.FilterGroup(2);
        Rec.SetRange("Document Type", Rec."Document Type"::Quote);
        Rec.FilterGroup(0);
    end;
}
