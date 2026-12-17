// Whoever decides what Magic CRM may read (PRD 0045 D5): the only set that changes Magic CRM Scope
// Setup. In both builds; Magic CRM Admin includes it.
permissionset 80123 "Magic CRM Scope Edit"
{
    Assignable = true;
    Caption = 'Magic CRM Scope Edit';
    Permissions =
        tabledata "Magic CRM Scope Setup" = RIMD,
        table "Magic CRM Scope Setup" = X,
        page "Magic CRM Scope Setup" = X,
        tabledata Item = R;
}
