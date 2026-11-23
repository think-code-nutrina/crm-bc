table 80100 "Magic CRM Setup"
{
    Caption = 'Magic CRM Setup';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key';
        }
        field(2; "Endpoint URL"; Text[250])
        {
            Caption = 'Endpoint URL';
            // The API host. PostgREST is served there; the product host is the app, and the
            // landing site serves neither.
            InitValue = 'https://auth.magic-crm.ro';
        }
        field(3; Enabled; Boolean)
        {
            Caption = 'Enabled';
        }
        field(4; "Anon Key"; Text[2048])
        {
            Caption = 'Anon key';
        }
        field(5; "Agent Email"; Text[250])
        {
            Caption = 'Agent email';
        }
    }

    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }
}
