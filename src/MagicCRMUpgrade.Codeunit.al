codeunit 80119 "Magic CRM Upgrade"
{
    Subtype = Upgrade;

    // The password stored before 0.4 is stored again, encrypted and for its address (CRM-522).
    trigger OnUpgradePerCompany()
    var
        Setup: Record "Magic CRM Setup";
        Credential: Codeunit "Magic CRM Credential";
    begin
        if Setup.Get() then
            Credential.Upgrade(Setup."Endpoint URL");
    end;
}
