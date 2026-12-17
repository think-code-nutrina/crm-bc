// contactsInformation under a customer: its company contact and every person of that company
// (CRM-247), so a person added to a customer in Business Central reaches the right company. Filled
// for the customer the page is linked to; a customer whose company has no contact has none.
page 80134 "Magic CRM API Contact Links"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'contactInformation';
    EntitySetName = 'contactsInformation';
    SourceTable = "Magic CRM Contact Link";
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
                field(contactId; Rec."Contact Id")
                {
                }
                field(contactNumber; Rec."Contact No.")
                {
                }
                field(contactType; Rec."Contact Type")
                {
                }
            }
        }
    }

    trigger OnFindRecord(Which: Text): Boolean
    begin
        Load();
        exit(Rec.Find(Which));
    end;

    // The customer the part is linked to (SubPageLink). Business Central puts a link's filter in a
    // filter group of its own, which GetFilter in group 0 would not see; every group is looked in.
    local procedure LinkFilter(): Text
    var
        Group: Integer;
        Found: Text;
        Current: Integer;
    begin
        Current := Rec.FilterGroup();
        for Group := 0 to 6 do begin
            Rec.FilterGroup(Group);
            if Found = '' then
                Found := Rec.GetFilter("Customer Id");
        end;
        Rec.FilterGroup(Current);
        exit(Found);
    end;

    local procedure Load()
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Records: Codeunit "Magic CRM Records";
        CustomerId: Guid;
        CompanyNo: Code[20];
    begin
        if not Evaluate(CustomerId, LinkFilter()) then
            exit;
        if Loaded.Contains(CustomerId) then
            exit;
        Loaded.Add(CustomerId);
        if not Customer.GetBySystemId(CustomerId) then
            exit;
        CompanyNo := Records.CompanyContactOf(Customer."No.");
        if CompanyNo = '' then
            exit;
        Contact.SetRange("Company No.", CompanyNo);
        if Contact.FindSet() then
            repeat
                Rec.Init();
                Rec."Customer Id" := CustomerId;
                Rec."Contact Id" := Contact.SystemId;
                Rec."Contact No." := Contact."No.";
                Rec."Contact Type" := Contact.Type;
                Rec.Insert();
            until Contact.Next() = 0;
    end;

    var
        Loaded: List of [Guid];
}
