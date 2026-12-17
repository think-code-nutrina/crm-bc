// Assigned to whoever sets the sync up and presses Connect (CRM-522): the only set that changes
// Magic CRM Setup. It includes Magic CRM Sync, so its holder can also run the job in the foreground.
// Rejected: one set for both, which let the job queue's user change where the password goes.
permissionset 80121 "Magic CRM Admin"
{
    Assignable = true;
    Caption = 'Magic CRM Admin';
    IncludedPermissionSets = "Magic CRM Sync", "Magic CRM Scope Edit";
    Permissions =
        tabledata "Magic CRM Setup" = RIMD,
        codeunit "Magic CRM Connect" = X,
        page "Magic CRM Setup" = X,
        page "Magic CRM Connect" = X;
}
