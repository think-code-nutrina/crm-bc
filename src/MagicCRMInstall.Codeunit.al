codeunit 80111 "Magic CRM Install"
{
    Subtype = Install;

    trigger OnInstallAppPerCompany()
    begin
        EnsureSetup();
        EnsureJob();
    end;

    local procedure EnsureSetup()
    var
        Setup: Record "Magic CRM Setup";
    begin
        if Setup.Get() then
            exit;
        Setup.Init();
        Setup.Insert();
    end;

    // The entry is a row this code inserts. An administrator changes the interval on the
    // Job Queue Entries page afterwards. The server still has to be running a background
    // session, or the row never starts.
    local procedure EnsureJob()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Magic CRM Sync");
        if not JobQueueEntry.IsEmpty() then
            exit;

        // Every fifteen minutes, all seven days. "Job Queue - Enqueue" inserts the row and sets it
        // Ready. Rejected: ScheduleRecurrentJobQueueEntry, which ties the entry to a record id and
        // has no description.
        JobQueueEntry.Init();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Magic CRM Sync";
        JobQueueEntry.Description := JobDescriptionTok;
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry."No. of Minutes between Runs" := 15;
        JobQueueEntry."Run on Mondays" := true;
        JobQueueEntry."Run on Tuesdays" := true;
        JobQueueEntry."Run on Wednesdays" := true;
        JobQueueEntry."Run on Thursdays" := true;
        JobQueueEntry."Run on Fridays" := true;
        JobQueueEntry."Run on Saturdays" := true;
        JobQueueEntry."Run on Sundays" := true;
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime();
        // A category of its own: a second scheduled entry of it waits while this one runs, instead
        // of starting a run Magic CRM answers busy (CRM-530). Run once clears the category, so this
        // only spares a run; the run's lease in Magic CRM is what keeps two from overlapping. The
        // dispatcher waits only when the category exists as a record.
        EnsureJobCategory();
        JobQueueEntry."Job Queue Category Code" := JobCategoryTok;
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JobQueueEntry);
    end;

    local procedure EnsureJobCategory()
    var
        JobQueueCategory: Record "Job Queue Category";
    begin
        if JobQueueCategory.Get(JobCategoryTok) then
            exit;
        JobQueueCategory.Init();
        JobQueueCategory.Code := JobCategoryTok;
        JobQueueCategory.Description := JobDescriptionTok;
        JobQueueCategory.Insert();
    end;

    var
        JobDescriptionTok: Label 'Magic CRM sync';
        JobCategoryTok: Label 'MAGICCRM', Locked = true;
}
