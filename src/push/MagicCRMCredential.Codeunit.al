// The sync agent's password (CRM-522). Connect makes it, or a person types it in for a server paired
// by hand, and every run signs in with it. What holds here holds for every way in:
//
// - It is a SecretText from the moment it is stored, and so are the access tokens and the
//   Authorization headers. A procedure that ever holds one as Text is [NonDebuggable]. app.json
//   lets no one debug the extension at all; these still hold if that is ever turned back on.
// - It is stored encrypted, together with the API address it was paired with, and a run sends it
//   to that address or nowhere. So a changed address means connecting again, however it changed:
//   the page, Connect's discovery, a configuration package. Rejected: clearing the password when
//   the field is validated, which is only one of those ways.
// - Magic CRM is called only at https addresses on magic-crm.ro or a subdomain of it. That holds
//   for the approver's sign-in too, so Connect cannot open a look-alike consent screen.
codeunit 80118 "Magic CRM Credential"
{
    Access = Internal;

    [NonDebuggable]
    procedure Store(Password: SecretText; Endpoint: Text)
    begin
        CheckAddress(Endpoint);
        // Online always encrypts. An on-premises server without an encryption key cannot, and
        // keeps it as Set does: Microsoft's own pattern for isolated storage.
        if EncryptionEnabled() then
            IsolatedStorage.SetEncrypted(PasswordKeyTok, Password, DataScope::Company)
        else
            IsolatedStorage.Set(PasswordKeyTok, Password, DataScope::Company);
        IsolatedStorage.Set(EndpointKeyTok, Endpoint, DataScope::Company);
    end;

    // Before 0.4 the password was stored as plain isolated storage, for no address in particular.
    // On upgrade it is stored again, encrypted, for the address the setup has now: the one every
    // run has been sending it to. Not a Magic CRM address: it is left alone, and the run asks for
    // Connect. Runs on every upgrade, and does nothing once the address is stored.
    [NonDebuggable]
    procedure Upgrade(Endpoint: Text)
    var
        Password: SecretText;
    begin
        if IsolatedStorage.Contains(EndpointKeyTok, DataScope::Company) then
            exit;
        if not IsolatedStorage.Get(PasswordKeyTok, DataScope::Company, Password) then
            exit;
        if not IsMagicCRM(Endpoint) then
            exit;
        Store(Password, Endpoint);
    end;

    // One sign-in a run, as the agent, at the address the password was paired with. The access
    // token it gives is the run's Bearer for an hour.
    [NonDebuggable]
    procedure SignIn(Setup: Record "Magic CRM Setup"): SecretText
    var
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Content: HttpContent;
        Answer: JsonObject;
        Token: JsonToken;
        Password: SecretText;
        PairedWith: Text;
        ResponseBody: Text;
    begin
        if not IsolatedStorage.Get(PasswordKeyTok, DataScope::Company, Password) then
            Error(NoPasswordErr);
        if Password.IsEmpty() then
            Error(NoPasswordErr);
        if not IsolatedStorage.Get(EndpointKeyTok, DataScope::Company, PairedWith) then
            PairedWith := '';
        if PairedWith <> Setup."Endpoint URL" then
            Error(NotPairedHereErr, Setup."Endpoint URL");
        CheckAddress(Setup."Endpoint URL");

        // The password goes in as it is, unescaped: SecretText cannot be escaped, and every password
        // stored is hex (Connect makes it so, and the setup page refuses anything else).
        Content.WriteFrom(SecretStrSubstNo(SignInBodyTok, JsonString(Setup."Agent Email"), Password));
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');

        Request.Method := 'POST';
        Request.SetRequestUri(Setup."Endpoint URL" + SignInPathTok);
        Request.Content := Content;
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('apikey', Setup."Anon Key");
        RequestHeaders.Add('Accept', 'application/json');

        if not Client.Send(Request, Response) then
            Error(NoAnswerErr, Setup."Endpoint URL");
        Response.Content.ReadAs(ResponseBody);
        if not Response.IsSuccessStatusCode() then
            Error(SignInErr, Response.HttpStatusCode(), ResponseBody);
        if not Answer.ReadFrom(ResponseBody) then
            Error(SignInErr, Response.HttpStatusCode(), ResponseBody);
        if not Answer.Get('access_token', Token) then
            Error(SignInErr, Response.HttpStatusCode(), ResponseBody);
        exit(Token.AsValue().AsText());
    end;

    // The Authorization header's value, for the agent's token or the approver's.
    procedure Bearer(Token: SecretText): SecretText
    begin
        exit(SecretStrSubstNo(BearerTok, Token));
    end;

    procedure CheckAddress(Url: Text)
    begin
        if not IsMagicCRM(Url) then
            Error(NotMagicCRMErr, Url);
    end;

    // https, and a host that is magic-crm.ro or under it. The host is the parsed one, so
    // https://app.magic-crm.ro@elsewhere.com and https://app.magic-crm.ro.elsewhere.com are refused.
    // Rejected: also allowing a loopback address, as Connect did before. Business Central runs on a
    // server, where nothing listens on its loopback for Magic CRM.
    local procedure IsMagicCRM(Url: Text): Boolean
    var
        UriHelper: Codeunit Uri;
        Host: Text;
    begin
        if not UriHelper.IsValidUri(Url) then
            exit(false);
        UriHelper.Init(Url);
        if LowerCase(UriHelper.GetScheme()) <> 'https' then
            exit(false);
        Host := LowerCase(UriHelper.GetHost());
        exit((Host = DomainTok) or Host.EndsWith('.' + DomainTok));
    end;

    // A JSON string, quotes and escapes included, for a body that also holds a secret: SecretText
    // cannot go into a JsonObject.
    procedure JsonString(Value: Text) Json: Text
    var
        JValue: JsonValue;
    begin
        JValue.SetValue(Value);
        JValue.WriteTo(Json);
    end;

    // Who changed the setup, and from what to what, in Business Central's Change Log Entries, whether
    // or not the change log is turned on: the API address, the agent and Enabled say where the
    // password goes. The base application logs its own permission tables this way.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Change Log Management", 'OnAfterIsAlwaysLoggedTable', '', false, false)]
    local procedure LogSetupChanges(TableID: Integer; var AlwaysLogTable: Boolean)
    begin
        if TableID = Database::"Magic CRM Setup" then
            AlwaysLogTable := true;
    end;

    var
        PasswordKeyTok: Label 'magic-crm-password', Locked = true;
        EndpointKeyTok: Label 'magic-crm-password-endpoint', Locked = true;
        DomainTok: Label 'magic-crm.ro', Locked = true;
        SignInPathTok: Label '/auth/v1/token?grant_type=password', Locked = true;
        SignInBodyTok: Label '{"email":%1,"password":"%2"}', Locked = true;
        BearerTok: Label 'Bearer %1', Locked = true;
        NoPasswordErr: Label 'Magic CRM has no password for this company. Connect on Magic CRM Setup.';
        NotPairedHereErr: Label 'The API address is now %1, not the one this company was connected with, so the sync does not sign in there. Connect again on Magic CRM Setup; for a server paired by hand, type the password again.', Comment = '%1 is the address.';
        NotMagicCRMErr: Label '%1 is not a Magic CRM address: it has to be https and on magic-crm.ro.', Comment = '%1 is the address.';
        SignInErr: Label 'Magic CRM refused the sign-in (%1): %2', Comment = '%1 is the status, %2 the body.';
        NoAnswerErr: Label 'Magic CRM at %1 did not answer.', Comment = '%1 is the endpoint.';
}
