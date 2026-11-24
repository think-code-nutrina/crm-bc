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
            Caption = 'API address';
            // The API host. PostgREST is served there; the product host is the app, and the
            // landing site serves neither. Filled in by Connect from the app's bc-connect.json.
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
            Caption = 'Agent';
        }
        // Where Connect finds the rest (PRD 0037 D5): the app serves bc-connect.json with the API
        // address, the anon key and this extension's OAuth client id. None of them is a secret.
        field(6; "App URL"; Text[250])
        {
            Caption = 'Magic CRM address';
            InitValue = 'https://app.magic-crm.ro';
        }
        field(7; "OAuth Client ID"; Text[250])
        {
            Caption = 'OAuth client id';
        }
        field(8; "Connected To"; Text[250])
        {
            Caption = 'Connected to';
            Editable = false;
        }
        field(9; "Connected At"; DateTime)
        {
            Caption = 'Connected on';
            Editable = false;
        }
        field(10; "Connected By"; Text[250])
        {
            Caption = 'Approved by';
            Editable = false;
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
