// One write, run on its own: `if Task.Run()` rolls back what a refused write did and leaves the next
// write to run (PRD 0035 D11, kept by PRD 0036). Rejected: running every write in the job's own
// transaction, where one customer Business Central refuses would undo the quote written before it
// and stop the run.
codeunit 80112 "Magic CRM Task"
{
    Access = Internal;

    trigger OnRun()
    var
        Writes: Codeunit "Magic CRM Writes";
    begin
        Clear(Answer);
        Outcome := '';
        Writes.Write(Work, Outcome, Answer);
    end;

    procedure SetWork(NewWork: JsonObject)
    begin
        Work := NewWork;
    end;

    // The write's outcome for the report: {key, outcome, body, record} or {key, outcome, error}.
    // A written outcome echoes the body exactly as Magic CRM sent it: it is what was written, and
    // Magic CRM records those fields as agreed.
    procedure Result(Succeeded: Boolean) Json: JsonObject
    var
        Records: Codeunit "Magic CRM Records";
    begin
        Json.Add('key', Records.TextOf(Work, 'key'));
        if not Succeeded then begin
            Json.Add('outcome', 'refused');
            Json.Add('error', CopyStr(GetLastErrorText(), 1, 2000));
            exit;
        end;
        Json.Add('outcome', Outcome);
        case Outcome of
            'written':
                begin
                    Json.Add('body', Records.ObjectOf(Work, 'body'));
                    Json.Add('record', Answer);
                end;
            'changed':
                Json.Add('record', Answer);
        end;
    end;

    var
        Work: JsonObject;
        Answer: JsonObject;
        Outcome: Text;
}
