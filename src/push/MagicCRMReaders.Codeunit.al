// The reads: one reader per synced table, each knowing its table and its cursor (PRD 0036).
//
// Magic CRM says which entities are due and hands back the cursor each one reached last time. The
// cursor is text Magic CRM stores and never reads - it is this codeunit's to shape - and blank reads
// from the start. Postgres moves it in the same transaction that applies the page, so a run that dies
// loses nothing (PRD 0036 D2). Rejected: keeping the cursors in a table of the extension's, which
// would move when the extension believed a page had arrived, and would go with an uninstall.
//
// Every cursor is SystemRowVersion where the table has one to give (D4): it grows with every insert
// and modify in the database, so "greater than the last one read" neither misses a row nor reads one
// twice. Rejected: SystemModifiedAt, which two rows written in one tick can share - they then fall on
// either side of a "ge" cursor - and which PRD 0035 had to sort on with SetView.
//
// A page holds at most page_size records, in cursor order, and fewer only when the table has nothing
// more past the cursor: that is how Postgres knows the entity is read to its end.
//
// What is read, and up to where, is Magic CRM Scope's, as for the Magic CRM API's pages (PRD 0045):
// every cursored read stops below the safe row version, read committed, so a row of a transaction
// still open is never passed by the cursor; contacts are the people of customers; items and orders
// are those Magic CRM Scope Setup allows. A record out of scope still moves the cursor past it.
//
// Run one piece at a time through `if Readers.Run()` (codeunit Magic CRM Sync): a read that fails -
// a permission the job queue's user lacks, a record that will not format - is skipped for this round
// and the others still go up.
codeunit 80115 "Magic CRM Readers"
{
    Access = Internal;

    trigger OnRun()
    begin
        Clear(Result);
        if Sweeping then
            Result := SweepIds(Entity)
        else
            Result := ReadPage(Piece);
    end;

    // One read of the answer's `reads`, to be carried out by Run().
    procedure SetRead(ReadObject: JsonObject)
    begin
        Piece := ReadObject;
        Entity := Records.TextOf(ReadObject, 'entity');
        Sweeping := false;
    end;

    // One sweep of the answer's `sweeps`, to be carried out by Run().
    procedure SetSweep(SweepEntity: Text)
    begin
        Entity := SweepEntity;
        Sweeping := true;
    end;

    // The page ({entity, records, from, cursor}) or the sweep ({entity, ids}) the last Run() made.
    procedure GetResult(): JsonObject
    begin
        exit(Result);
    end;

    procedure ReadPage(ReadObject: JsonObject) Page: JsonObject
    var
        List: JsonArray;
        Cursor: Text;
        ReadFrom: Text;
        PageSize: Integer;
    begin
        Cursor := Records.TextOf(ReadObject, 'cursor');
        ReadFrom := Cursor;
        PageSize := Records.IntegerOf(ReadObject, 'page_size');
        if PageSize <= 0 then
            PageSize := 200;
        case Records.TextOf(ReadObject, 'entity') of
            'customer':
                Cursor := ReadCustomers(Cursor, PageSize, List);
            'contact':
                Cursor := ReadContacts(Cursor, PageSize, List);
            'item':
                Cursor := ReadItems(Cursor, PageSize, List);
            'order':
                Cursor := ReadOrders(Cursor, PageSize, List);
            'ledger', 'ledger_window':
                Cursor := ReadLedger(Cursor, PageSize, Records.TextOf(ReadObject, 'from'), List);
            'customer_entry':
                Cursor := ReadCustomerEntries(Cursor, PageSize, List);
            'dimension':
                ReadDimensions(List);
            'zone':
                ReadZones(Records.TextOf(ReadObject, 'dimension'), List);
            'company_dimension':
                ReadCompanyDimensions(Records.ArrayOf(ReadObject, 'dimensions'), List);
            'salesperson':
                ReadSalespeople(List);
            'company_information':
                ReadCompanyInformation(List);
            else
                Error(UnknownEntityErr, Records.TextOf(ReadObject, 'entity'));
        end;
        Page.Add('entity', Records.TextOf(ReadObject, 'entity'));
        Page.Add('records', List);
        // A whole entity has no cursor: every record goes up every time. The others carry the cursor
        // they were read from too (`from`, not the ledger window's `from` date): Magic CRM moves its
        // cursor only from there, so a page read from a cursor that has moved since changes nothing
        // (CRM-530).
        if not IsWhole(Records.TextOf(ReadObject, 'entity')) then begin
            Page.Add('from', ReadFrom);
            Page.Add('cursor', Cursor);
        end;
    end;

    local procedure IsWhole(ReadEntity: Text): Boolean
    begin
        exit((ReadEntity = 'dimension') or (ReadEntity = 'zone') or (ReadEntity = 'company_dimension') or (ReadEntity = 'salesperson') or (ReadEntity = 'company_information'));
    end;

    // ---------- customers and contacts: SystemRowVersion ----------

    // SetCurrentKey on SystemRowVersion asks the server to sort on a field no base-table key names.
    // The page has to be in cursor order or paging skips rows, so the sort is asked for anyway; how
    // fast it is on a large table is checked on the test Business Central (PRD 0036 D4), and the way
    // out, if it is slow, is a key added by a tableextension.
    local procedure ReadCustomers(Cursor: Text; PageSize: Integer; var List: JsonArray): Text
    var
        Customer: Record Customer;
        Taken: Integer;
    begin
        Customer.ReadIsolation := IsolationLevel::ReadCommitted;
        Customer.SetCurrentKey(SystemRowVersion);
        Customer.SetFilter(SystemRowVersion, '>%1&<%2', BigOf(Cursor), Scope.SafeRowVersion());
        if Customer.FindSet() then
            repeat
                List.Add(Records.CustomerJson(Customer, true));
                Cursor := BigText(Customer.SystemRowVersion);
                Taken += 1;
            until (Customer.Next() = 0) or (Taken >= PageSize);
        exit(Cursor);
    end;

    local procedure ReadContacts(Cursor: Text; PageSize: Integer; var List: JsonArray): Text
    var
        Contact: Record Contact;
        Taken: Integer;
    begin
        Contact.ReadIsolation := IsolationLevel::ReadCommitted;
        Contact.SetCurrentKey(SystemRowVersion);
        Contact.SetFilter(SystemRowVersion, '>%1&<%2', BigOf(Cursor), Scope.SafeRowVersion());
        if Contact.FindSet() then
            repeat
                if Scope.ContactInScope(Contact) then begin
                    List.Add(Records.ContactJson(Contact));
                    Taken += 1;
                end;
                Cursor := BigText(Contact.SystemRowVersion);
            until (Contact.Next() = 0) or (Taken >= PageSize);
        exit(Cursor);
    end;

    // ---------- items: the item's version, and its stock ----------

    // "rv:<Item SystemRowVersion>;ile:<Item Ledger Entry No.>". Inventory is a FlowField: a ledger
    // entry moves an item's stock without touching the Item row, so the row's version alone never
    // sees it (D5). After the items that changed, the items of the ledger entries past `ile` are sent
    // again. A first read reads every item anyway, so it starts `ile` at the ledger's end instead of
    // walking the whole history. Rejected: reading every item's inventory on every run.
    local procedure ReadItems(Cursor: Text; PageSize: Integer; var List: JsonArray): Text
    var
        Item: Record Item;
        Entry: Record "Item Ledger Entry";
        Seen: Dictionary of [Code[20], Boolean];
        RowVersion: BigInteger;
        Safe: BigInteger;
        EntryNo: Integer;
        Taken: Integer;
    begin
        Safe := Scope.SafeRowVersion();
        RowVersion := BigOf(Part(Cursor, 'rv'));
        Entry.ReadIsolation := IsolationLevel::ReadCommitted;
        Entry.SetFilter(SystemRowVersion, '<%1', Safe);
        if Part(Cursor, 'ile') <> '' then
            EntryNo := IntegerOfText(Part(Cursor, 'ile'))
        else
            if Entry.FindLast() then
                EntryNo := Entry."Entry No.";

        Item.ReadIsolation := IsolationLevel::ReadCommitted;
        Item.SetCurrentKey(SystemRowVersion);
        Item.SetFilter(SystemRowVersion, '>%1&<%2', RowVersion, Safe);
        if Item.FindSet() then
            repeat
                if Scope.ItemInScope(Item) then begin
                    List.Add(Records.ItemJson(Item));
                    Seen.Add(Item."No.", true);
                    Taken += 1;
                end;
                RowVersion := Item.SystemRowVersion;
            until (Item.Next() = 0) or (Taken >= PageSize);

        if Taken < PageSize then begin
            Entry.SetFilter("Entry No.", '>%1', EntryNo);
            if Entry.FindSet() then
                repeat
                    if not Seen.ContainsKey(Entry."Item No.") then begin
                        Seen.Add(Entry."Item No.", true);
                        if Scope.ItemNumberInScope(Entry."Item No.") and Item.Get(Entry."Item No.") then begin
                            List.Add(Records.ItemJson(Item));
                            Taken += 1;
                        end;
                    end;
                    EntryNo := Entry."Entry No.";
                until (Entry.Next() = 0) or (Taken >= PageSize);
        end;
        exit(StrSubstNo(ItemCursorTok, BigText(RowVersion), Format(EntryNo, 0, 9)));
    end;

    // ---------- orders: the header's version, and its lines' ----------

    // "h:<Sales Header SystemRowVersion>;l:<Sales Line SystemRowVersion>". Editing a line does not
    // modify its header row, so the header's version alone misses an order whose lines changed (D5).
    // After the orders whose header changed, the orders of the lines past `l` are sent. A first read
    // reads every order anyway, so it starts `l` at the newest line.
    local procedure ReadOrders(Cursor: Text; PageSize: Integer; var List: JsonArray): Text
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Seen: Dictionary of [Code[20], Boolean];
        HeaderVersion: BigInteger;
        LineVersion: BigInteger;
        Safe: BigInteger;
        Taken: Integer;
    begin
        Safe := Scope.SafeRowVersion();
        HeaderVersion := BigOf(Part(Cursor, 'h'));
        SalesLine.ReadIsolation := IsolationLevel::ReadCommitted;
        if Part(Cursor, 'l') <> '' then
            LineVersion := BigOf(Part(Cursor, 'l'))
        else begin
            SalesLine.SetCurrentKey(SystemRowVersion);
            SalesLine.SetRange("Document Type", SalesLine."Document Type"::Order);
            SalesLine.SetFilter(SystemRowVersion, '<%1', Safe);
            if SalesLine.FindLast() then
                LineVersion := SalesLine.SystemRowVersion;
        end;

        SalesHeader.ReadIsolation := IsolationLevel::ReadCommitted;
        SalesHeader.SetCurrentKey(SystemRowVersion);
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Order);
        Scope.ApplyOrderScope(SalesHeader);
        SalesHeader.SetFilter(SystemRowVersion, '>%1&<%2', HeaderVersion, Safe);
        if SalesHeader.FindSet() then
            repeat
                List.Add(Records.DocumentJson(SalesHeader, true));
                Seen.Add(SalesHeader."No.", true);
                HeaderVersion := SalesHeader.SystemRowVersion;
                Taken += 1;
            until (SalesHeader.Next() = 0) or (Taken >= PageSize);

        if Taken < PageSize then begin
            SalesLine.Reset();
            SalesLine.SetCurrentKey(SystemRowVersion);
            SalesLine.SetRange("Document Type", SalesLine."Document Type"::Order);
            SalesLine.SetFilter(SystemRowVersion, '>%1&<%2', LineVersion, Safe);
            // The header is looked up with the scope still on it: a line of an order out of scope
            // finds nothing, and only moves the cursor.
            SalesHeader.SetRange(SystemRowVersion);
            if SalesLine.FindSet() then
                repeat
                    if not Seen.ContainsKey(SalesLine."Document No.") then begin
                        Seen.Add(SalesLine."Document No.", true);
                        SalesHeader.SetRange("No.", SalesLine."Document No.");
                        if SalesHeader.FindFirst() then begin
                            List.Add(Records.DocumentJson(SalesHeader, true));
                            Taken += 1;
                        end;
                    end;
                    LineVersion := SalesLine.SystemRowVersion;
                until (SalesLine.Next() = 0) or (Taken >= PageSize);
        end;
        exit(StrSubstNo(OrderCursorTok, BigText(HeaderVersion), BigText(LineVersion)));
    end;

    // ---------- the sales ledger: Entry No. ----------

    // Entries are only ever added, so Entry No. - the primary key - is the cursor, as it was for the
    // agent. The window (`from`) is the same read limited to recent posting dates, for amounts that
    // move after posting (docs/erp-sync.md#the-sales-ledger).
    local procedure ReadLedger(Cursor: Text; PageSize: Integer; FromText: Text; var List: JsonArray): Text
    var
        Entry: Record "Item Ledger Entry";
        FromDate: Date;
        Taken: Integer;
    begin
        Entry.ReadIsolation := IsolationLevel::ReadCommitted;
        Entry.SetRange("Entry Type", Entry."Entry Type"::Sale);
        Entry.SetFilter(SystemRowVersion, Scope.BoundFilter());
        Entry.SetFilter("Entry No.", '>%1', IntegerOfText(Cursor));
        if FromText <> '' then begin
            if not Evaluate(FromDate, FromText, 9) then
                Error(BadDateErr, FromText);
            Entry.SetFilter("Posting Date", '>=%1', FromDate);
        end;
        if Entry.FindSet() then
            repeat
                List.Add(Records.LedgerJson(Entry));
                Cursor := Format(Entry."Entry No.", 0, 9);
                Taken += 1;
            until (Entry.Next() = 0) or (Taken >= PageSize);
        exit(Cursor);
    end;

    // ---------- what customers owe: the open entries, Entry No. ----------

    // Every open Cust. Ledger Entry, every pass, by Entry No. from the start (PRD 0038). Not what
    // changed: a payment applied to an invoice changes its Remaining Amount through Detailed Cust.
    // Ledg. Entry and modifies the invoice's own row only when it closes, so a part-payment leaves no
    // version to follow. Magic CRM deletes what a whole pass did not see: it is no longer open.
    local procedure ReadCustomerEntries(Cursor: Text; PageSize: Integer; var List: JsonArray): Text
    var
        Entry: Record "Cust. Ledger Entry";
        Taken: Integer;
    begin
        Entry.ReadIsolation := IsolationLevel::ReadCommitted;
        Entry.SetRange(Open, true);
        Entry.SetFilter(SystemRowVersion, Scope.BoundFilter());
        Entry.SetFilter("Entry No.", '>%1', IntegerOfText(Cursor));
        if Entry.FindSet() then
            repeat
                List.Add(Records.CustomerEntryJson(Entry));
                Cursor := Format(Entry."Entry No.", 0, 9);
                Taken += 1;
            until (Entry.Next() = 0) or (Taken >= PageSize);
        exit(Cursor);
    end;

    // ---------- whole ----------

    local procedure ReadDimensions(var List: JsonArray)
    var
        Dimension: Record Dimension;
    begin
        if Dimension.FindSet() then
            repeat
                List.Add(Records.DimensionJson(Dimension));
            until Dimension.Next() = 0;
    end;

    // Each customer's value of the one dimension chosen for sales zones.
    local procedure ReadZones(DimensionCode: Text; var List: JsonArray)
    var
        DefaultDimension: Record "Default Dimension";
    begin
        if DimensionCode = '' then
            exit;
        DefaultDimension.SetRange("Table ID", Database::Customer);
        DefaultDimension.SetRange("Dimension Code", CopyStr(DimensionCode, 1, MaxStrLen(DefaultDimension."Dimension Code")));
        if DefaultDimension.FindSet() then
            repeat
                List.Add(Records.DefaultDimensionJson(DefaultDimension));
            until DefaultDimension.Next() = 0;
    end;

    // Each customer's value of every dimension mirrored onto companies (PRD 0039 D12): the same
    // records as the zone read, for a list of codes, whole. Codes are joined into one filter
    // ('ZONA|SEG'); a code too long for the field cannot be a dimension of this company and is skipped.
    local procedure ReadCompanyDimensions(Codes: JsonArray; var List: JsonArray)
    var
        DefaultDimension: Record "Default Dimension";
        Token: JsonToken;
        Code: Text;
        Filter: Text;
    begin
        foreach Token in Codes do
            if Token.IsValue() then begin
                Code := Token.AsValue().AsText();
                if (Code <> '') and (StrLen(Code) <= MaxStrLen(DefaultDimension."Dimension Code")) and (StrPos(Code, '|') = 0) then begin
                    if Filter <> '' then
                        Filter += '|';
                    Filter += '''' + Code + '''';
                end;
            end;
        if Filter = '' then
            exit;
        DefaultDimension.SetRange("Table ID", Database::Customer);
        DefaultDimension.SetFilter("Dimension Code", Filter);
        if DefaultDimension.FindSet() then
            repeat
                List.Add(Records.DefaultDimensionJson(DefaultDimension));
            until DefaultDimension.Next() = 0;
    end;

    local procedure ReadSalespeople(var List: JsonArray)
    var
        Salesperson: Record "Salesperson/Purchaser";
    begin
        if Salesperson.FindSet() then
            repeat
                List.Add(Records.SalespersonJson(Salesperson));
            until Salesperson.Next() = 0;
    end;

    local procedure ReadCompanyInformation(var List: JsonArray)
    var
        CompanyInformation: Record "Company Information";
    begin
        if CompanyInformation.Get() then
            List.Add(Records.CompanyInformationJson(CompanyInformation));
    end;

    // ---------- the sweep: ids only ----------

    // Every SystemId of the entity, for Postgres to compare with what it has linked. Only the id is
    // loaded: a sweep of every customer must not format every customer.
    procedure SweepIds(SweepEntity: Text) Json: JsonObject
    var
        Ids: JsonArray;
    begin
        case SweepEntity of
            'customer':
                SweepCustomers(Ids);
            'contact':
                SweepContacts(Ids);
            'item':
                SweepItems(Ids);
            'order':
                SweepDocuments("Sales Document Type"::Order, Ids);
            'quote':
                SweepDocuments("Sales Document Type"::Quote, Ids);
            else
                Error(UnknownEntityErr, SweepEntity);
        end;
        Json.Add('entity', SweepEntity);
        Json.Add('ids', Ids);
    end;

    local procedure SweepCustomers(var Ids: JsonArray)
    var
        Customer: Record Customer;
    begin
        Customer.SetLoadFields("No.");
        if Customer.FindSet() then
            repeat
                Ids.Add(Records.IdText(Customer.SystemId));
            until Customer.Next() = 0;
    end;

    local procedure SweepContacts(var Ids: JsonArray)
    var
        Contact: Record Contact;
    begin
        Contact.SetLoadFields("No.", "Company No.");
        if Contact.FindSet() then
            repeat
                if Scope.ContactInScope(Contact) then
                    Ids.Add(Records.IdText(Contact.SystemId));
            until Contact.Next() = 0;
    end;

    local procedure SweepItems(var Ids: JsonArray)
    var
        Item: Record Item;
    begin
        Item.SetLoadFields("No.");
        if Item.FindSet() then
            repeat
                if Scope.ItemInScope(Item) then
                    Ids.Add(Records.IdText(Item.SystemId));
            until Item.Next() = 0;
    end;

    local procedure SweepDocuments(DocumentType: Enum "Sales Document Type"; var Ids: JsonArray)
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.SetLoadFields("No.");
        SalesHeader.SetRange("Document Type", DocumentType);
        if DocumentType = DocumentType::Order then
            Scope.ApplyOrderScope(SalesHeader);
        if SalesHeader.FindSet() then
            repeat
                Ids.Add(Records.IdText(SalesHeader.SystemId));
            until SalesHeader.Next() = 0;
    end;

    // ---------- cursors ----------

    // One named part of a cursor like "rv:184467;ile:9921"; blank when it is not there.
    local procedure Part(Cursor: Text; Name: Text): Text
    var
        Segment: Text;
    begin
        foreach Segment in Cursor.Split(';') do
            if Segment.StartsWith(Name + ':') then
                exit(CopyStr(Segment, StrLen(Name) + 2));
        exit('');
    end;

    local procedure BigOf(Value: Text): BigInteger
    var
        Number: BigInteger;
    begin
        if Evaluate(Number, Value, 9) then
            exit(Number);
        exit(0);
    end;

    local procedure IntegerOfText(Value: Text): Integer
    var
        Number: Integer;
    begin
        if Evaluate(Number, Value, 9) then
            exit(Number);
        exit(0);
    end;

    local procedure BigText(Value: BigInteger): Text
    begin
        exit(Format(Value, 0, 9));
    end;

    var
        Records: Codeunit "Magic CRM Records";
        Scope: Codeunit "Magic CRM Scope";
        Piece: JsonObject;
        Result: JsonObject;
        Entity: Text;
        Sweeping: Boolean;
        ItemCursorTok: Label 'rv:%1;ile:%2', Locked = true;
        OrderCursorTok: Label 'h:%1;l:%2', Locked = true;
        UnknownEntityErr: Label 'The extension does not read %1.', Comment = '%1 is the entity Magic CRM asked for.';
        BadDateErr: Label '%1 is not a date (YYYY-MM-DD).', Comment = '%1 is the text Magic CRM sent.';
}
