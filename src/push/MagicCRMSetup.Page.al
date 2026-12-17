page 80130 "Magic CRM Setup"
{
    Caption = 'Magic CRM Setup';
    PageType = Card;
    SourceTable = "Magic CRM Setup";
    ApplicationArea = All;
    UsageCategory = Administration;
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(Connection)
            {
                Caption = 'Connection';
                field("App URL"; Rec."App URL")
                {
                    ToolTip = 'Where Magic CRM is. Connect opens its sign-in from here. The extension calls Magic CRM; nothing calls back.';
                }
                field("Connected To"; Rec."Connected To")
                {
                    ToolTip = 'The Magic CRM organization this company syncs with.';
                }
                field("Connected By"; Rec."Connected By")
                {
                    ToolTip = 'Who approved the connection in Magic CRM. The sync does not act as them: it signs in as the organization''s sync agent.';
                }
                field("Connected At"; Rec."Connected At")
                {
                    ToolTip = 'When the connection was approved.';
                }
                field(Agent; Rec."Agent Email")
                {
                    Editable = false;
                    ToolTip = 'The sync agent''s account in Magic CRM, made by Connect. Its password is stored for this company and shown to nobody.';
                }
                field(Enabled; Rec.Enabled)
                {
                    ToolTip = 'While this is off the job queue task runs and does not call out. Connect turns it on.';
                }
                field("Read Only"; Rec."Read Only")
                {
                    ToolTip = 'While this is on, the sync only reads: nothing from Magic CRM is written to Business Central (customers, contacts, salespeople, quotes, items). Magic CRM is told, and refuses the changes that could not be written.';
                }
            }
            // Filled in by Connect from Magic CRM (PRD 0037 D5). Typed in only for an environment
            // whose Magic CRM does not say yet; none of the three is a secret.
            group(Advanced)
            {
                Caption = 'Advanced';
                field("Endpoint URL"; Rec."Endpoint URL")
                {
                    ToolTip = 'Magic CRM''s API address, an https address on magic-crm.ro. Filled in by Connect. The sync''s password is sent only to the address it was connected with: change this and the sync stops until it is connected again.';
                }
                field("Anon Key"; Rec."Anon Key")
                {
                    ToolTip = 'Magic CRM''s public API key. Filled in by Connect.';
                }
                field("OAuth Client ID"; Rec."OAuth Client ID")
                {
                    ToolTip = 'This extension''s client id at Magic CRM''s sign-in. Filled in by Connect.';
                }
            }
            // On-premises cannot Connect yet: its sign-in lands on its own server, which Magic CRM's
            // sign-in does not know (PRD 0037, Still open). Until then it is paired by hand and the
            // agent's email and password are typed here (docs/erp-bc-container.md, step 9.3).
            group(PairedByHand)
            {
                Caption = 'Paired by hand (on-premises)';
                field("Agent Email"; Rec."Agent Email")
                {
                    Caption = 'Agent email';
                    ToolTip = 'Only for a server paired by hand. Connect fills this in itself.';
                }
                field(Password; Password)
                {
                    Caption = 'Password';
                    ExtendedDatatype = Masked;
                    ToolTip = 'Only for a server paired by hand: the 64 hexadecimal characters pairing made. Stored encrypted for this company and for the API address above, not on the setup row; leave it blank to keep the one already stored. Set the API address first.';

                    // Hex only: it is sent unescaped (Magic CRM Credential), and every pairing makes
                    // hex, so anything else is a paste gone wrong - the token, or a space.
                    trigger OnValidate()
                    var
                        Credential: Codeunit "Magic CRM Credential";
                    begin
                        if Password = '' then
                            exit;
                        if DelChr(Password, '=', HexTok) <> '' then
                            Error(NotHexErr);
                        Credential.Store(Password, Rec."Endpoint URL");
                        Password := '';
                    end;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Connect)
            {
                Caption = 'Connect';
                ToolTip = 'Sign in to Magic CRM as an owner or admin and approve. Magic CRM makes a sync account for this company; connecting again replaces it.';
                Image = LinkWeb;

                trigger OnAction()
                var
                    MagicCRMConnect: Codeunit "Magic CRM Connect";
                begin
                    CurrPage.SaveRecord();
                    MagicCRMConnect.Connect(Rec);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Navigation)
        {
            action(Scope)
            {
                Caption = 'What Magic CRM reads';
                ToolTip = 'Choose which items and whose orders leave Business Central. Contacts are always only the people of customers.';
                Image = EditFilter;
                RunObject = page "Magic CRM Scope Setup";
            }
        }
        area(Promoted)
        {
            actionref(Connect_Promoted; Connect)
            {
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
        [NonDebuggable]
        Password: Text;
        HexTok: Label '0123456789abcdefABCDEF', Locked = true;
        NotHexErr: Label 'A password from pairing is 64 hexadecimal characters (0-9, a-f). Paste the one pairing printed, not the pairing token.';
}
