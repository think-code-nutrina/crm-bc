// A customer's contacts, as contactsInformation lists them under a customer: filled for the page that
// shows them, never stored. A customer has no field naming its company contact (that is Contact
// Business Relation), so no page part can link Contact to Customer directly.
table 80102 "Magic CRM Contact Link"
{
    Caption = 'Magic CRM Contact Link';
    DataClassification = SystemMetadata;
    TableType = Temporary;

    fields
    {
        field(1; "Customer Id"; Guid)
        {
        }
        field(2; "Contact Id"; Guid)
        {
        }
        field(3; "Contact No."; Code[20])
        {
        }
        field(4; "Contact Type"; Enum "Contact Type")
        {
        }
    }

    keys
    {
        key(PK; "Customer Id", "Contact Id")
        {
            Clustered = true;
        }
    }
}
