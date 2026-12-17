// contacts (entity 2): the people of customers only (D6, Magic CRM Scope), and their companies'
// contacts. Cursor: systemRowVersion, bounded.
page 80135 "Magic CRM API Contacts"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'contact';
    EntitySetName = 'contacts';
    SourceTable = Contact;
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
                field(type; Rec.Type)
                {
                }
                field(companyNumber; Rec."Company No.")
                {
                }
                field(displayName; Rec.Name)
                {
                }
                field(jobTitle; Rec."Job Title")
                {
                }
                field(email; Rec."E-Mail")
                {
                }
                field(phoneNumber; Rec."Phone No.")
                {
                }
                field(mobilePhoneNumber; Rec."Mobile Phone No.")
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
        while Found and not Scope.ContactInScope(Rec) do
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
            if Scope.ContactInScope(Rec) then
                Moved += Step;
        end;
        exit(Moved);
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
}
