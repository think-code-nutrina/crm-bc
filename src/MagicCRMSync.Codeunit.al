codeunit 80110 "Magic CRM Sync"
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    begin
        Sync();
    end;

    // One run is rounds of one outbound call each. Business Central never listens. A call hands up
    // the answers to what the previous call handed out and takes the next reads and writes; the run
    // goes on while there is work, so a first sync is minutes, not a round per fifteen-minute run.
    // Rejected: one round per run. The run stops starting rounds after MaxRunMinutes, and its last
    // call then hands up the answers and takes nothing (p_limit 0), so no task waits dispatched
    // until the claim takes it back.
    local procedure Sync()
    var
        Setup: Record "Magic CRM Setup";
        Results: JsonArray;
        Work: JsonArray;
        Token: Text;
        Started: DateTime;
        Stop: Boolean;
    begin
        if not Setup.Get() then
            Error(NotSetUpErr);
        if not Setup.Enabled then
            exit;
        if (Setup."Endpoint URL" = '') or (Setup."Anon Key" = '') or (Setup."Agent Email" = '') then
            Error(NotSetUpErr);

        // One sign-in a run. A token lives an hour, and a run stops starting rounds well before.
        Token := AccessToken(Setup);
        Started := CurrentDateTime();
        repeat
            Work := Exchange(Setup, Token, Results, BatchSize());
            Results := Carry(Work);
            Stop := (Work.Count() = 0) or (CurrentDateTime() - Started > MaxRunMinutes() * 60000);
        until Stop;
        if Results.Count() > 0 then
            Exchange(Setup, Token, Results, 0);
    end;

    // Every piece of work in its own transaction (codeunit Magic CRM Task): a write Business
    // Central refuses is rolled back and answered with its status, and the next one still runs.
    local procedure Carry(Work: JsonArray) Results: JsonArray
    var
        Piece: JsonToken;
    begin
        foreach Piece in Work do
            Results.Add(RunOne(Piece.AsObject()));
    end;

    local procedure RunOne(Work: JsonObject): JsonObject
    var
        Task: Codeunit "Magic CRM Task";
        Succeeded: Boolean;
    begin
        Task.SetWork(Work);
        // Codeunit.Run refuses to start inside a write transaction.
        Commit();
        Succeeded := Task.Run();
        exit(Task.Result(Succeeded));
    end;

    local procedure Exchange(Setup: Record "Magic CRM Setup"; Token: Text; Results: JsonArray; Limit: Integer): JsonArray
    var
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Content: HttpContent;
        Payload: JsonObject;
        Changes: JsonObject;
        Answer: JsonObject;
        WorkToken: JsonToken;
        Work: JsonArray;
        Body: Text;
        ResponseBody: Text;
    begin
        Changes.Add('results', Results);
        Payload.Add('p_version', ExtensionVersion());
        Payload.Add('p_changes', Changes);
        Payload.Add('p_limit', Limit);
        Payload.WriteTo(Body);

        Content.WriteFrom(Body);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');

        Request.Method := 'POST';
        Request.SetRequestUri(Setup."Endpoint URL" + ExchangePathTok);
        Request.Content := Content;
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('apikey', Setup."Anon Key");
        RequestHeaders.Add('Authorization', SecretTok + ' ' + Token);
        RequestHeaders.Add('Accept', 'application/json');

        if not Client.Send(Request, Response) then
            Error(NoAnswerErr, Setup."Endpoint URL");
        Response.Content.ReadAs(ResponseBody);
        if not Response.IsSuccessStatusCode() then
            Error(RefusedErr, Response.HttpStatusCode(), ResponseBody);
        if not Answer.ReadFrom(ResponseBody) then
            Error(RefusedErr, Response.HttpStatusCode(), ResponseBody);
        if Answer.Get('work', WorkToken) then
            if WorkToken.IsArray() then
                Work := WorkToken.AsArray();
        exit(Work);
    end;

    // A pasted access token dies within the hour, and this job runs every fifteen minutes. The
    // password is what the agent stores too; each run signs in and uses the token from that.
    local procedure AccessToken(Setup: Record "Magic CRM Setup"): Text
    var
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Content: HttpContent;
        Body: JsonObject;
        Answer: JsonObject;
        Token: JsonToken;
        Payload: Text;
        ResponseBody: Text;
        Password: Text;
    begin
        if not IsolatedStorage.Get(PasswordKeyTok, DataScope::Company, Password) then
            Error(NoPasswordErr);
        if Password = '' then
            Error(NoPasswordErr);

        Body.Add('email', Setup."Agent Email");
        Body.Add('password', Password);
        Body.WriteTo(Payload);
        Content.WriteFrom(Payload);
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

    local procedure ExtensionVersion(): Text
    var
        Info: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(Info);
        exit(Format(Info.AppVersion));
    end;

    // At most 20 results go up in one call (erp_extension_exchange refuses more).
    local procedure BatchSize(): Integer
    begin
        exit(10);
    end;

    local procedure MaxRunMinutes(): Integer
    begin
        exit(30);
    end;

    var
        ExchangePathTok: Label '/rest/v1/rpc/erp_extension_exchange', Locked = true;
        SignInPathTok: Label '/auth/v1/token?grant_type=password', Locked = true;
        SecretTok: Label 'Bearer', Locked = true;
        PasswordKeyTok: Label 'magic-crm-password', Locked = true;
        NotSetUpErr: Label 'Magic CRM is not set up for this company.';
        NoPasswordErr: Label 'Magic CRM has no password for this company.';
        SignInErr: Label 'Magic CRM refused the sign-in (%1): %2', Comment = '%1 is the status, %2 the body.';
        NoAnswerErr: Label 'Magic CRM at %1 did not answer.', Comment = '%1 is the endpoint.';
        RefusedErr: Label 'Magic CRM answered %1: %2', Comment = '%1 is the status, %2 the body.';
}
