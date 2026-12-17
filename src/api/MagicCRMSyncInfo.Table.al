// syncInfo's one record, made when it is read (PRD 0045, The info endpoint).
table 80103 "Magic CRM Sync Info"
{
    Caption = 'Magic CRM Sync Info';
    DataClassification = SystemMetadata;
    TableType = Temporary;

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
        }
        field(2; "Contract Version"; Text[10])
        {
        }
        field(3; Implementation; Text[100])
        {
        }
        field(4; "Implementation Version"; Text[30])
        {
        }
        field(5; Entities; Text[1024])
        {
        }
        field(6; "Local Currency"; Code[10])
        {
        }
        field(7; "Safe Row Version"; BigInteger)
        {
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
