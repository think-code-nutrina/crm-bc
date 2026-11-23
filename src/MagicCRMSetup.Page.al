page 80130 "Magic CRM Setup"
{
    Caption = 'Magic CRM Setup';
    PageType = Card;
    SourceTable = "Magic CRM Setup";
    ApplicationArea = All;
    UsageCategory = Administration;

    layout
    {
        area(Content)
        {
            group(Connection)
            {
                Caption = 'Connection';
                field("Endpoint URL"; Rec."Endpoint URL")
                {
                    ToolTip = 'The Magic CRM API host. The extension calls it; nothing calls back.';
                }
                field("Anon Key"; Rec."Anon Key")
                {
                    ToolTip = 'The anon key, the same one the sync agent sends as apikey.';
                }
                field("Agent Email"; Rec."Agent Email")
                {
                    ToolTip = 'The sync agent''s account. Its password is stored for this company, not on this row.';
                }
                field(Enabled; Rec.Enabled)
                {
                    ToolTip = 'While this is off the job queue task runs and does not call out.';
                }
                field(Password; Password)
                {
                    Caption = 'Password';
                    ExtendedDatatype = Masked;
                    ToolTip = 'The agent''s password. Stored for this company, not on the setup row. Leave it blank to keep the one already stored.';

                    trigger OnValidate()
                    begin
                        if Password = '' then
                            exit;
                        IsolatedStorage.Set(PasswordKeyTok, Password, DataScope::Company);
                        Password := '';
                    end;
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        if not Rec.Get() then begin
            Rec.Init();
            Rec.Insert();
        end;
    end;

    var
        Password: Text;
        PasswordKeyTok: Label 'magic-crm-password', Locked = true;
}
