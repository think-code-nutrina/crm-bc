// customers (PRD 0045, entity 1): every customer, with the contacts of its company under
// contactsInformation. Cursor: systemRowVersion, bounded (Magic CRM Scope).
page 80133 "Magic CRM API Customers"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'customer';
    EntitySetName = 'customers';
    SourceTable = Customer;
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
                field(displayName; Rec.Name)
                {
                }
                field(taxRegistrationNumber; Rec."VAT Registration No.")
                {
                }
                field(phoneNumber; Rec."Phone No.")
                {
                }
                field(email; Rec."E-Mail")
                {
                }
                field(website; Rec."Home Page")
                {
                }
                field(addressLine1; Rec.Address)
                {
                }
                field(city; Rec.City)
                {
                }
                field(state; Rec.County)
                {
                }
                field(postalCode; Rec."Post Code")
                {
                }
                field(country; Rec."Country/Region Code")
                {
                }
                field(blocked; Rec.Blocked)
                {
                }
                field(creditLimit; Rec."Credit Limit (LCY)")
                {
                }
                field(salespersonCode; Rec."Salesperson Code")
                {
                }
                field(systemRowVersion; Rec.SystemRowVersion)
                {
                }
                field(lastModifiedDateTime; Rec.SystemModifiedAt)
                {
                }
                part(contactsInformation; "Magic CRM API Contact Links")
                {
                    EntityName = 'contactInformation';
                    EntitySetName = 'contactsInformation';
                    SubPageLink = "Customer Id" = field(SystemId);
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

    var
        Scope: Codeunit "Magic CRM Scope";
}
