codeunit 80110 "Magic CRM Sync"
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    begin
        Sync();
    end;

    // One run is rounds of one outbound call each (PRD 0036, How a run works). Business Central never
    // listens. The first call reports nothing and the answer is the state: what to read, what to sweep
    // and what to write. The run writes, reads and sweeps, then reports it all in the next call, whose
    // answer is the state for the round after. Magic CRM keeps the cursors and applies each page with
    // its cursor in one transaction, so nothing here has to be remembered between runs.
    //
    // The run goes on while the answer has anything in it, so a first sync is minutes, not a round per
    // fifteen-minute run. After MaxRunMinutes it starts no new round: its last call reports what was
    // done and its answer is not acted on - the next run asks again.
    local procedure Sync()
    var
        Setup: Record "Magic CRM Setup";
        Answer: JsonObject;
        Report: JsonObject;
        Token: Text;
        Started: DateTime;
    begin
        if not Setup.Get() then
            Error(NotSetUpErr);
        if not Setup.Enabled then
            exit;
        if (Setup."Endpoint URL" = '') or (Setup."Anon Key" = '') or (Setup."Agent Email" = '') then
            Error(NotSetUpErr);

        // One sign-in a run. A token lives an hour, and a run stops starting rounds well before.
        Token := AccessToken(Setup);
        ReportSettings(Setup, Token);
        ReadOnly := Setup."Read Only";
        Started := CurrentDateTime();
        Answer := Exchange(Setup, Token, Report);
        while HasWork(Answer) do begin
            Report := Carry(Answer);
            Answer := Exchange(Setup, Token, Report);
            if CurrentDateTime() - Started > MaxRunMinutes() * 60000 then
                exit;
        end;
    end;

    // Paused, or nothing due: the answer is empty and the run ends.
    local procedure HasWork(Answer: JsonObject): Boolean
    begin
        if Records.TextOf(Answer, 'status') <> 'active' then
            exit(false);
        exit((Records.ArrayOf(Answer, 'reads').Count() > 0) or
             (Records.ArrayOf(Answer, 'sweeps').Count() > 0) or
             (Records.ArrayOf(Answer, 'writes').Count() > 0));
    end;

    // The round: writes to Business Central first, then the reads and the sweeps. An update is only
    // written if the record is still the version Magic CRM last saw, so writing first cannot overwrite
    // a change made here; one made in between comes back as `changed` (PRD 0036, step 2).
    local procedure Carry(Answer: JsonObject) Report: JsonObject
    var
        Writes: JsonArray;
        Pages: JsonArray;
        Sweeps: JsonArray;
        Piece: JsonToken;
    begin
        // Magic CRM hands out no writes while it knows this is read-only; this holds even if it did not
        // hear yet, so the guarantee is the switch's, not the server's.
        if not ReadOnly then
            foreach Piece in Records.ArrayOf(Answer, 'writes') do
                if Piece.IsObject() then
                    Writes.Add(WriteOne(Piece.AsObject()));
        foreach Piece in Records.ArrayOf(Answer, 'reads') do
            if Piece.IsObject() then
                ReadOne(Piece.AsObject(), Pages);
        foreach Piece in Records.ArrayOf(Answer, 'sweeps') do
            if Piece.IsValue() then
                SweepOne(Piece.AsValue().AsText(), Sweeps);
        Report.Add('writes', Writes);
        Report.Add('pages', Pages);
        Report.Add('sweeps', Sweeps);
    end;

    // Each write in its own transaction (codeunit Magic CRM Task): one Business Central refuses is
    // rolled back and answered with its words, and the next one still runs.
    local procedure WriteOne(Work: JsonObject): JsonObject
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

    // A read that fails is skipped for this round and reported as nothing: its cursor stays where it
    // was in Magic CRM, so the next round reads the same records again. Rejected: failing the run,
    // which would also lose the pages read before it.
    local procedure ReadOne(Read: JsonObject; var Pages: JsonArray)
    var
        Readers: Codeunit "Magic CRM Readers";
    begin
        Readers.SetRead(Read);
        Commit();
        if Readers.Run() then
            Pages.Add(Readers.GetResult());
    end;

    local procedure SweepOne(Entity: Text; var Sweeps: JsonArray)
    var
        Readers: Codeunit "Magic CRM Readers";
    begin
        Readers.SetSweep(Entity);
        Commit();
        if Readers.Run() then
            Sweeps.Add(Readers.GetResult());
    end;

    local procedure Exchange(Setup: Record "Magic CRM Setup"; Token: Text; Report: JsonObject): JsonObject
    var
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Content: HttpContent;
        Payload: JsonObject;
        Answer: JsonObject;
        Body: Text;
        ResponseBody: Text;
    begin
        Payload.Add('p_version', ExtensionVersion());
        Payload.Add('p_report', Report);
        Payload.WriteTo(Body);

        Content.WriteFrom(Body);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');

        Request.Method := 'POST';
        Request.SetRequestUri(Setup."Endpoint URL" + SyncPathTok);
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
        exit(Answer);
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

    // Before each run: whether this is read-only, and how often the job queue entry runs, for Magic
    // CRM to act on and to show (CRM-508). A run that cannot say so does not go on to write.
    local procedure ReportSettings(Setup: Record "Magic CRM Setup"; Token: Text)
    var
        JobQueueEntry: Record "Job Queue Entry";
        Client: HttpClient;
        Request: HttpRequestMessage;
        Response: HttpResponseMessage;
        RequestHeaders: HttpHeaders;
        ContentHeaders: HttpHeaders;
        Content: HttpContent;
        Payload: JsonObject;
        Body: Text;
        ResponseBody: Text;
    begin
        Payload.Add('p_read_only', Setup."Read Only");
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Magic CRM Sync");
        if JobQueueEntry.FindFirst() and (JobQueueEntry."No. of Minutes between Runs" > 0) then
            Payload.Add('p_run_minutes', JobQueueEntry."No. of Minutes between Runs");
        Payload.WriteTo(Body);

        Content.WriteFrom(Body);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');
        Request.Method := 'POST';
        Request.SetRequestUri(Setup."Endpoint URL" + SettingsPathTok);
        Request.Content := Content;
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('apikey', Setup."Anon Key");
        RequestHeaders.Add('Authorization', SecretTok + ' ' + Token);
        RequestHeaders.Add('Accept', 'application/json');

        if not Client.Send(Request, Response) then
            Error(NoAnswerErr, Setup."Endpoint URL");
        if not Response.IsSuccessStatusCode() then begin
            Response.Content.ReadAs(ResponseBody);
            Error(RefusedErr, Response.HttpStatusCode(), ResponseBody);
        end;
    end;

    local procedure ExtensionVersion(): Text
    var
        Info: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(Info);
        exit(Format(Info.AppVersion));
    end;

    local procedure MaxRunMinutes(): Integer
    begin
        exit(30);
    end;

    var
        Records: Codeunit "Magic CRM Records";
        ReadOnly: Boolean;
        SyncPathTok: Label '/rest/v1/rpc/erp_bc_sync', Locked = true;
        SettingsPathTok: Label '/rest/v1/rpc/erp_extension_settings', Locked = true;
        SignInPathTok: Label '/auth/v1/token?grant_type=password', Locked = true;
        SecretTok: Label 'Bearer', Locked = true;
        PasswordKeyTok: Label 'magic-crm-password', Locked = true;
        NotSetUpErr: Label 'Magic CRM is not set up for this company.';
        NoPasswordErr: Label 'Magic CRM has no password for this company.';
        SignInErr: Label 'Magic CRM refused the sign-in (%1): %2', Comment = '%1 is the status, %2 the body.';
        NoAnswerErr: Label 'Magic CRM at %1 did not answer.', Comment = '%1 is the endpoint.';
        RefusedErr: Label 'Magic CRM answered %1: %2', Comment = '%1 is the status, %2 the body.';
}
