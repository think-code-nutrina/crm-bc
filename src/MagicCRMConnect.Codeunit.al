// Connect, as the Shopify connector connects a shop (PRD 0037). An owner or admin approves on Magic
// CRM's consent screen; the code comes back through Business Central's landing page; the token it is
// exchanged for is that person's, and is used for two calls only: which organizations they may
// connect, and erp_extension_connect, which makes the organization's sync agent with a password made
// here, already paired. The token is then dropped. Every run signs in as the agent (Magic CRM Sync),
// so the sync's rights are the agent's, never the approver's.
//
// Authorization code with PKCE, no client secret: a secret in an extension any tenant can download is
// not one. The authorize URL is built here, as Shopify builds its own, because the OAuth2 codeunit
// cannot add the PKCE parameters (microsoft/BCApps#787).
codeunit 80116 "Magic CRM Connect"
{
    [NonDebuggable]
    procedure Connect(var Setup: Record "Magic CRM Setup")
    var
        Token: SecretText;
        Approver: Text;
        Org: Text;
        OrgName: Text;
        Password: SecretText;
        Answer: JsonObject;
    begin
        Discover(Setup);
        Credential.CheckAddress(Setup."Endpoint URL");
        if (Setup."Anon Key" = '') or (Setup."OAuth Client ID" = '') then
            Error(NotDiscoveredErr, Setup."App URL");

        Token := SignIn(Setup);
        Approver := WhoApproved(Setup, Token);
        ChooseOrganization(Setup, Token, Org, OrgName);

        // 244 random bits, as erp_agent_create makes them (PRD 0037 D4). Nobody sees it.
        Password := RandomHex() + RandomHex();
        Answer := CallJson(Setup, Token, ConnectPathTok, ConnectBody(Org, Password));

        Credential.Store(Password, Setup."Endpoint URL");
        Setup."Agent Email" := CopyStr(Records.TextOf(Answer, 'email'), 1, MaxStrLen(Setup."Agent Email"));
        Setup."Connected To" := CopyStr(Records.TextOf(Answer, 'organization'), 1, MaxStrLen(Setup."Connected To"));
        Setup."Connected By" := CopyStr(Approver, 1, MaxStrLen(Setup."Connected By"));
        Setup."Connected At" := CurrentDateTime();
        Setup.Enabled := true;
        Setup.Modify();
        Message(ConnectedMsg, Setup."Connected To");
    end;

    // The app serves bc-connect.json, written by its container from its own configuration (PRD 0037
    // D5): the API address, the anon key and this extension's OAuth client id. Fields already filled
    // in by hand (Advanced) are kept, so an environment whose app does not serve it yet still connects.
    local procedure Discover(var Setup: Record "Magic CRM Setup")
    var
        Client: HttpClient;
        Response: HttpResponseMessage;
        Doc: JsonObject;
        Body: Text;
        Url: Text;
    begin
        Url := Setup."App URL".TrimEnd('/');
        if Url = '' then
            exit;
        Credential.CheckAddress(Url);
        if not Client.Get(Url + DiscoveryPathTok, Response) then
            exit;
        if not Response.IsSuccessStatusCode() then
            exit;
        Response.Content.ReadAs(Body);
        if not Doc.ReadFrom(Body) then
            exit;
        // Validated: an address that is not Magic CRM's is refused before it is saved.
        if Records.TextOf(Doc, 'api') <> '' then
            Setup.Validate("Endpoint URL", CopyStr(Records.TextOf(Doc, 'api').TrimEnd('/'), 1, MaxStrLen(Setup."Endpoint URL")));
        if Records.TextOf(Doc, 'anon_key') <> '' then
            Setup."Anon Key" := CopyStr(Records.TextOf(Doc, 'anon_key'), 1, MaxStrLen(Setup."Anon Key"));
        if Records.TextOf(Doc, 'client_id') <> '' then
            Setup."OAuth Client ID" := CopyStr(Records.TextOf(Doc, 'client_id'), 1, MaxStrLen(Setup."OAuth Client ID"));
        Setup.Modify();
        Commit();
    end;

    // The consent screen in Business Central's own window, then the code for a token.
    [NonDebuggable]
    local procedure SignIn(Setup: Record "Magic CRM Setup"): SecretText
    var
        OAuth2: Codeunit OAuth2;
        UriHelper: Codeunit Uri;
        ConnectPage: Page "Magic CRM Connect";
        RedirectUrl: Text;
        Verifier: Text;
        State: Text;
        Url: Text;
        Code: Text;
        ReturnedState: Text;
        Body: Text;
        Answer: JsonObject;
        AccessToken: JsonToken;
    begin
        OAuth2.GetDefaultRedirectURL(RedirectUrl);
        Verifier := RandomHex() + RandomHex();
        State := RandomHex();
        Url := Setup."Endpoint URL" + AuthorizePathTok +
            '?response_type=code' +
            '&client_id=' + UriHelper.EscapeDataString(Setup."OAuth Client ID") +
            '&redirect_uri=' + UriHelper.EscapeDataString(RedirectUrl) +
            '&scope=' + UriHelper.EscapeDataString('openid email') +
            '&state=' + State +
            '&code_challenge=' + Challenge(Verifier) +
            '&code_challenge_method=S256';

        ConnectPage.SetAuthorizeUrl(Url);
        Commit();
        ConnectPage.RunModal();
        if ConnectPage.GetFailure() <> '' then
            Error(ConnectPage.GetFailure());
        ParseAnswer(ConnectPage.GetAnswer(), Code, ReturnedState);
        if Code = '' then
            Error(NoCodeErr);
        if ReturnedState <> State then
            Error(StateErr);

        Body := 'grant_type=authorization_code' +
            '&code=' + UriHelper.EscapeDataString(Code) +
            '&redirect_uri=' + UriHelper.EscapeDataString(RedirectUrl) +
            '&client_id=' + UriHelper.EscapeDataString(Setup."OAuth Client ID") +
            '&code_verifier=' + Verifier;
        Answer := AsObject(Send(Setup, 'POST', Setup."Endpoint URL" + TokenPathTok, 'application/x-www-form-urlencoded', Body, NoSecret));
        if not Answer.Get('access_token', AccessToken) then
            Error(NoTokenErr);
        exit(AccessToken.AsValue().AsText());
    end;

    local procedure WhoApproved(Setup: Record "Magic CRM Setup"; Token: SecretText): Text
    begin
        exit(Records.TextOf(AsObject(Send(Setup, 'GET', Setup."Endpoint URL" + UserPathTok, '', NoSecret, Token)), 'email'));
    end;

    // The only one directly; several, asked. Commas are taken out of the names for the menu.
    local procedure ChooseOrganization(Setup: Record "Magic CRM Setup"; Token: SecretText; var Org: Text; var OrgName: Text)
    var
        List: JsonArray;
        Item: JsonToken;
        Ids: List of [Text];
        Names: List of [Text];
        Menu: Text;
        Choice: Integer;
        Arguments: Text;
        Body: Text;
    begin
        Arguments := '{}';
        Body := Send(Setup, 'POST', Setup."Endpoint URL" + OrgsPathTok, 'application/json', Arguments, Token);
        if not List.ReadFrom(Body) then
            Error(RefusedErr, Body);
        foreach Item in List do
            if Item.IsObject() then begin
                Ids.Add(Records.TextOf(Item.AsObject(), 'id'));
                Names.Add(Records.TextOf(Item.AsObject(), 'name'));
            end;
        case Ids.Count() of
            0:
                Error(NoOrganizationErr);
            1:
                Choice := 1;
            else begin
                foreach Body in Names do begin
                    if Menu <> '' then
                        Menu += ',';
                    Menu += Body.Replace(',', ' ');
                end;
                Choice := StrMenu(Menu, 1, ChooseOrgQst);
                if Choice = 0 then
                    Error('');
            end;
        end;
        Org := Ids.Get(Choice);
        OrgName := Names.Get(Choice);
    end;

    // The password is hex (Connect makes it), so it goes in unescaped: SecretText cannot be escaped.
    local procedure ConnectBody(Org: Text; Password: SecretText): SecretText
    var
        EnvironmentInformation: Codeunit "Environment Information";
        Info: ModuleInfo;
        Name: Text;
    begin
        NavApp.GetCurrentModuleInfo(Info);
        Name := CompanyName();
        if EnvironmentInformation.GetEnvironmentName() <> '' then
            Name += ' (' + EnvironmentInformation.GetEnvironmentName() + ')';
        exit(SecretStrSubstNo(ConnectBodyTok, Credential.JsonString(Org), Password, Credential.JsonString(Name), Credential.JsonString(Format(Info.AppVersion))));
    end;

    local procedure CallJson(Setup: Record "Magic CRM Setup"; Token: SecretText; Path: Text; Body: SecretText): JsonObject
    begin
        exit(AsObject(Send(Setup, 'POST', Setup."Endpoint URL" + Path, 'application/json', Body, Token)));
    end;

    // One request. A refusal is shown in Magic CRM's words: PostgREST's message and hint, or Auth's.
    // The answer to the code is the approver's token, so this and AsObject are not debuggable.
    [NonDebuggable]
    local procedure Send(Setup: Record "Magic CRM Setup"; Method: Text; Url: Text; ContentType: Text; Body: SecretText; Token: SecretText): Text
    var
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Content: HttpContent;
        ResponseBody: Text;
    begin
        Request.Method := Method;
        Request.SetRequestUri(Url);
        if ContentType <> '' then begin
            Content.WriteFrom(Body);
            Content.GetHeaders(ContentHeaders);
            if ContentHeaders.Contains('Content-Type') then
                ContentHeaders.Remove('Content-Type');
            ContentHeaders.Add('Content-Type', ContentType);
            Request.Content := Content;
        end;
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('apikey', Setup."Anon Key");
        RequestHeaders.Add('Accept', 'application/json');
        if not Token.IsEmpty() then
            RequestHeaders.Add('Authorization', Credential.Bearer(Token));

        if not Client.Send(Request, Response) then
            Error(NoAnswerErr, Setup."Endpoint URL");
        Response.Content.ReadAs(ResponseBody);
        if not Response.IsSuccessStatusCode() then
            Error(RefusedErr, Words(ResponseBody));
        exit(ResponseBody);
    end;

    local procedure Words(Body: Text): Text
    var
        Json: JsonObject;
        Said: Text;
    begin
        if not Json.ReadFrom(Body) then
            exit(Body);
        Said := Records.TextOf(Json, 'message');
        if Said = '' then
            Said := Records.TextOf(Json, 'error_description');
        if Said = '' then
            Said := Records.TextOf(Json, 'msg');
        if Records.TextOf(Json, 'hint') <> '' then
            Said += ' ' + Records.TextOf(Json, 'hint');
        if Said = '' then
            exit(Body);
        exit(Said);
    end;

    [NonDebuggable]
    local procedure AsObject(Body: Text) Json: JsonObject
    begin
        if not Json.ReadFrom(Body) then
            Error(RefusedErr, Body);
    end;

    // code=...&state=..., as OAuthLanding.htm passes it on; a trailing '#' is dropped, as Shopify does.
    local procedure ParseAnswer(Answer: Text; var Code: Text; var State: Text)
    var
        UriHelper: Codeunit Uri;
        Pair: Text;
        Parts: List of [Text];
    begin
        Answer := Answer.TrimStart('?').TrimEnd('#');
        foreach Pair in Answer.Split('&') do begin
            Parts := Pair.Split('=');
            if Parts.Count() = 2 then
                case Parts.Get(1) of
                    'code':
                        Code := UriHelper.UnescapeDataString(Parts.Get(2));
                    'state':
                        State := UriHelper.UnescapeDataString(Parts.Get(2));
                end;
        end;
    end;

    // S256: the verifier's SHA-256, base64url without padding (RFC 7636).
    local procedure Challenge(Verifier: Text): Text
    var
        CryptographyManagement: Codeunit "Cryptography Management";
        HashAlgorithmType: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        exit(CryptographyManagement.GenerateHashAsBase64String(Verifier, HashAlgorithmType::SHA256).Replace('+', '-').Replace('/', '_').TrimEnd('='));
    end;

    // 122 random bits as 32 hex characters. A version 4 GUID is drawn from the platform's
    // cryptographic generator.
    local procedure RandomHex(): Text
    begin
        exit(DelChr(LowerCase(Format(CreateGuid(), 0, 4)), '=', '-'));
    end;

    var
        Records: Codeunit "Magic CRM Records";
        Credential: Codeunit "Magic CRM Credential";
        // No token, or no body: a literal does not convert to SecretText where an argument wants one.
        NoSecret: SecretText;
        DiscoveryPathTok: Label '/bc-connect.json', Locked = true;
        AuthorizePathTok: Label '/auth/v1/oauth/authorize', Locked = true;
        TokenPathTok: Label '/auth/v1/oauth/token', Locked = true;
        UserPathTok: Label '/auth/v1/user', Locked = true;
        OrgsPathTok: Label '/rest/v1/rpc/erp_extension_orgs', Locked = true;
        ConnectPathTok: Label '/rest/v1/rpc/erp_extension_connect', Locked = true;
        ConnectBodyTok: Label '{"p_org":%1,"p_password":"%2","p_name":%3,"p_version":%4}', Locked = true;
        ConnectedMsg: Label 'Connected to %1. The sync runs from the job queue entry "Magic CRM sync".', Comment = '%1 is the organization.';
        ChooseOrgQst: Label 'Which Magic CRM organization should this company sync with?';
        NotDiscoveredErr: Label 'Magic CRM at %1 did not say how to connect. Check the Magic CRM address, or fill in the API address, anon key and OAuth client id under Advanced.', Comment = '%1 is the address.';
        NoCodeErr: Label 'Magic CRM did not send a code back. Keep the window that says "Waiting for Magic CRM" open until you have approved, and try again.';
        StateErr: Label 'The answer from Magic CRM does not belong to this request. Try again.';
        NoTokenErr: Label 'Magic CRM did not give a token for the code.';
        NoOrganizationErr: Label 'You are not an owner or admin of any Magic CRM organization. Sign in to Magic CRM as one, or ask one to press Connect.';
        NoAnswerErr: Label 'Magic CRM at %1 did not answer. Is Allow HttpClient Requests on for this extension (Extension Management, Configure)?', Comment = '%1 is the address.';
        RefusedErr: Label 'Magic CRM refused: %1', Comment = '%1 is what it said.';
}
