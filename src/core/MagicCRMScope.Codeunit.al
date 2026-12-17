// What leaves Business Central, and up to where: the same answer for both transports (PRD 0045, Two
// builds, one source). Magic CRM Sync's readers call it before they read; Magic CRM API's pages call
// it when they open and as they step from record to record.
//
// The scope (D5, D6), decided here and never by the client:
//   - contacts: only the people of customers - a contact whose company contact is a customer's
//     (Contact Business Relation). Vendors' and prospects' people stay in Business Central.
//   - items: only those Magic CRM Scope Setup's item filter allows (a partner's "no raw materials").
//   - orders: only those of the salespeople Magic CRM Scope Setup allows, when it names any.
// The ledgers are scoped by their pages and readers themselves (sales entries, open entries).
//
// The bound (D4): SystemRowVersion is given when a row is written, not when its transaction
// commits. A read between the two sees a later row first, moves its cursor past it, and never sees
// the earlier one. Every row below Database.MinimumActiveRowVersion() is committed, so every cursored
// read stops there, read committed. A page bounded so can come back short while a transaction is
// open: that only means "read to the end for now", and the next read starts from the same cursor.
// Rejected: re-reading the last minutes every time, which costs every read and still has no bound
// for a long posting.
codeunit 80117 "Magic CRM Scope"
{
    Access = Internal;

    // ---------- the bound ----------

    // Every row with a version below this is committed.
    procedure SafeRowVersion(): BigInteger
    begin
        exit(Database.MinimumActiveRowVersion());
    end;

    // The bound as a filter: SystemRowVersion < SafeRowVersion().
    procedure BoundFilter(): Text
    begin
        exit(StrSubstNo(BelowTok, Format(SafeRowVersion(), 0, 9)));
    end;

    // ---------- contacts: the people of customers ----------

    // A contact leaves when its company contact is a customer's: the company contact itself, and every
    // person under it. A person with no company, and the people of vendors, banks and prospects, stay.
    procedure ContactInScope(Contact: Record Contact): Boolean
    var
        Relation: Record "Contact Business Relation";
        InScope: Boolean;
    begin
        if Contact."Company No." = '' then
            exit(false);
        if CompanyIsCustomer.Get(Contact."Company No.", InScope) then
            exit(InScope);
        Relation.SetRange("Contact No.", Contact."Company No.");
        Relation.SetRange("Link to Table", Relation."Link to Table"::Customer);
        InScope := not Relation.IsEmpty();
        CompanyIsCustomer.Set(Contact."Company No.", InScope);
        exit(InScope);
    end;

    // ---------- items: Magic CRM Scope Setup's item filter ----------

    procedure ItemInScope(Item: Record Item): Boolean
    begin
        exit(ItemNumberInScope(Item."No."));
    end;

    // By number, for a stock movement: one lookup per item, remembered.
    procedure ItemNumberInScope(ItemNo: Code[20]): Boolean
    var
        Allowed: Record Item;
        InScope: Boolean;
    begin
        LoadSetup();
        if ItemView = '' then
            exit(true);
        if ItemIsInScope.Get(ItemNo, InScope) then
            exit(InScope);
        Allowed.SetView(ItemView);
        // In a filter group of its own, so a filter on "No." in the view still holds.
        Allowed.FilterGroup(10);
        Allowed.SetRange("No.", ItemNo);
        Allowed.FilterGroup(0);
        InScope := not Allowed.IsEmpty();
        ItemIsInScope.Set(ItemNo, InScope);
        exit(InScope);
    end;

    // ---------- orders: the salespeople Magic CRM Scope Setup allows ----------

    // Applied to Sales Header as a filter (in the caller's filter group), so Business Central selects
    // the orders itself rather than this codeunit skipping them one by one.
    procedure ApplyOrderScope(var SalesHeader: Record "Sales Header")
    begin
        LoadSetup();
        if SalespersonFilter <> '' then
            SalesHeader.SetFilter("Salesperson Code", SalespersonFilter);
    end;

    // ---------- stepping over what is out of scope ----------

    // The direction a page's OnFindRecord steps in when the record it found is out of scope: '-',
    // '>' and '=' look forward, '+' and '<' back. Each scoped page loops itself (OnFindRecord,
    // OnNextRecord) on its own Rec, so the record it lands on is the page's. Rejected: one filter listing
    // every allowed number, which a large company would make longer than a filter may be; and stepping
    // through a RecordRef here, which would move a copy of the page's record rather than the record.
    procedure StepFor(Which: Text): Integer
    begin
        if (StrPos(Which, '+') > 0) or (CopyStr(Which, 1, 1) = '<') then
            exit(-1);
        exit(1);
    end;

    // ---------- the setup ----------

    local procedure LoadSetup()
    var
        ScopeSetup: Record "Magic CRM Scope Setup";
    begin
        if SetupLoaded then
            exit;
        SetupLoaded := true;
        if not ScopeSetup.Get() then
            exit;
        ItemView := ScopeSetup."Item Filter";
        SalespersonFilter := ScopeSetup."Order Salespeople";
    end;

    var
        CompanyIsCustomer: Dictionary of [Code[20], Boolean];
        ItemIsInScope: Dictionary of [Code[20], Boolean];
        ItemView: Text;
        SalespersonFilter: Text;
        SetupLoaded: Boolean;
        BelowTok: Label '<%1', Locked = true;
}
