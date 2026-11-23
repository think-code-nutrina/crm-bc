// One piece of work, run on its own: `if Task.Run()` rolls back what a failed write did and leaves
// the next piece of work to run. Rejected: running every piece in the job's own transaction, where
// one customer Business Central refuses would undo the quote written before it and stop the run.
codeunit 80112 "Magic CRM Task"
{
    Access = Internal;

    trigger OnRun()
    var
        Records: Codeunit "Magic CRM Records";
        Writes: Codeunit "Magic CRM Writes";
        Rows: JsonArray;
    begin
        // A failure is Business Central refusing the request unless the step says otherwise
        // (404 not there, 409 changed since the CRM read it).
        Status := 400;
        if Records.TextOf(Work, 'method') = 'GET' then begin
            if Records.TextOf(Work, 'external_id') <> '' then
                Answer.Add('record', Records.ReadOne(Work, Status))
            else begin
                Records.ReadPage(Work, Rows);
                Answer.Add('records', Rows);
            end;
        end else
            Answer.Add('record', Writes.Write(Work, Status));
        Status := 0;
    end;

    procedure SetWork(NewWork: JsonObject)
    begin
        Work := NewWork;
    end;

    // The answer for the task: its page or row, or how Business Central refused it.
    procedure Result(Succeeded: Boolean) Json: JsonObject
    var
        Token: JsonToken;
        Name: Text;
    begin
        Work.Get('task_id', Token);
        Json.Add('task_id', Token);
        if Succeeded then begin
            foreach Name in Answer.Keys() do begin
                Answer.Get(Name, Token);
                Json.Add(Name, Token);
            end;
            exit;
        end;
        if Status = 0 then
            Status := 400;
        Json.Add('http_status', Status);
        Json.Add('error', CopyStr(GetLastErrorText(), 1, 2000));
    end;

    var
        Work: JsonObject;
        Answer: JsonObject;
        Status: Integer;
}
