// What a read hands back: Business Central's records in the JSON its API v2.0 would have sent.
//
// Postgres composes every read as an API request and already knows what each field of the answer
// means (docs/erp-sync.md#what-is-synced). So the extension reads its tables and writes the same
// field names, the same enum encoding (a space as _x0020_) and the same shapes - contactsInformation
// under a customer, salesOrderLines under an order. Rejected: a shape of the extension's own, which
// erp_apply_read would have had to learn beside the API's.
//
// The filter is the subset Postgres sends and the dummy Business Central accepts
// (apps/mock-bc/internal/odata): <field> eq|ne|gt|ge|lt|le <value>, joined by and. Anything else is
// refused with the reason, as a read that cannot be answered exactly must not be answered roughly.
codeunit 80113 "Magic CRM Records"
{
    Access = Internal;

    // A list read: the page, at most `top` records, in `orderby` order.
    procedure ReadPage(Work: JsonObject; var Records: JsonArray)
    var
        RecRef: RecordRef;
        Path: Text;
        Expand: Text;
        Select: Text;
        Top: Integer;
        Taken: Integer;
    begin
        Path := TextOf(Work, 'path');
        Expand := TextOf(Work, 'expand');
        Select := TextOf(Work, 'select');
        Top := IntegerOf(Work, 'top');
        Open(RecRef, Path);
        Sort(RecRef, Path, TextOf(Work, 'orderby'));
        Fixed(RecRef, Path);
        ApplyFilter(RecRef, Path, TextOf(Work, 'filter'));
        if RecRef.FindSet() then
            repeat
                Records.Add(RecordJson(RecRef, Path, Expand, Select));
                Taken += 1;
            until (RecRef.Next() = 0) or ((Top > 0) and (Taken >= Top));
    end;

    // One record by its id: a refresh. Not there is 404, which asks the sweep (CRM-316).
    procedure ReadOne(Work: JsonObject; var Status: Integer): JsonObject
    var
        RecRef: RecordRef;
        Path: Text;
    begin
        Path := TextOf(Work, 'path');
        Open(RecRef, BasePath(Path));
        if not FindById(RecRef, BasePath(Path), TextOf(Work, 'external_id')) then begin
            Status := 404;
            Error(NotFoundErr, Path);
        end;
        exit(RecordJson(RecRef, BasePath(Path), TextOf(Work, 'expand'), TextOf(Work, 'select')));
    end;

    procedure BasePath(Path: Text): Text
    begin
        if StrPos(Path, '(') > 0 then
            exit(CopyStr(Path, 1, StrPos(Path, '(') - 1));
        exit(Path);
    end;

    procedure Open(var RecRef: RecordRef; Path: Text)
    begin
        case Path of
            '/customers':
                RecRef.Open(Database::Customer);
            '/contacts':
                RecRef.Open(Database::Contact);
            '/items':
                RecRef.Open(Database::Item);
            '/salesOrders', '/salesQuotes':
                RecRef.Open(Database::"Sales Header");
            '/itemLedgerEntries':
                RecRef.Open(Database::"Item Ledger Entry");
            '/dimensions':
                RecRef.Open(Database::Dimension);
            '/defaultDimensions':
                RecRef.Open(Database::"Default Dimension");
            '/salespeoplePurchasers':
                RecRef.Open(Database::"Salesperson/Purchaser");
            '/companyInformation':
                RecRef.Open(Database::"Company Information");
            else
                Error(UnknownPathErr, Path);
        end;
    end;

    // An order and a quote are both Sales Header rows. A read of one must not see the other, and an
    // id of a quote must not answer a read of orders - the dummy service's `only` does the same.
    procedure FindById(var RecRef: RecordRef; Path: Text; ExternalId: Text): Boolean
    var
        Id: Guid;
    begin
        if not Evaluate(Id, ExternalId) then
            exit(false);
        if not RecRef.GetBySystemId(Id) then
            exit(false);
        exit(InScope(RecRef, Path));
    end;

    local procedure InScope(var RecRef: RecordRef; Path: Text): Boolean
    var
        SalesHeader: Record "Sales Header";
    begin
        if RecRef.Number <> Database::"Sales Header" then
            exit(true);
        RecRef.SetTable(SalesHeader);
        case Path of
            '/salesOrders':
                exit(SalesHeader."Document Type" = SalesHeader."Document Type"::Order);
            '/salesQuotes':
                exit(SalesHeader."Document Type" = SalesHeader."Document Type"::Quote);
        end;
        exit(false);
    end;

    local procedure Fixed(var RecRef: RecordRef; Path: Text)
    var
        SalesHeader: Record "Sales Header";
        FldRef: FieldRef;
    begin
        if RecRef.Number <> Database::"Sales Header" then
            exit;
        RecRef.FilterGroup(2);
        FldRef := RecRef.Field(SalesHeader.FieldNo("Document Type"));
        if Path = '/salesQuotes' then
            FldRef.SetRange(SalesHeader."Document Type"::Quote)
        else
            FldRef.SetRange(SalesHeader."Document Type"::Order);
        RecRef.FilterGroup(0);
    end;

    // lastModifiedDateTime is the cursor of every pull, entryNumber the ledger's, number a look-up.
    // The view is set before any filter: SetView replaces the filters as well as the order.
    // Sorting on SystemModifiedAt, which no base-table key names, is a sort the server does for
    // the read; that it accepts it on our test Business Central is not yet confirmed (PRD 0035).
    local procedure Sort(var RecRef: RecordRef; Path: Text; OrderBy: Text)
    var
        FieldNo: Integer;
    begin
        if OrderBy = '' then
            exit;
        FieldNo := FieldFor(RecRef, Path, OrderBy);
        if FieldNo = 0 then
            Error(UnknownOrderErr, OrderBy, Path);
        RecRef.SetView(StrSubstNo(SortingTok, RecRef.Field(FieldNo).Name));
    end;

    // ---------- the filter ----------

    procedure ApplyFilter(var RecRef: RecordRef; Path: Text; Filter: Text)
    var
        Tokens: List of [Text];
        Quoted: List of [Boolean];
        FldRef: FieldRef;
        Name: Text;
        Op: Text;
        FieldNo: Integer;
        i: Integer;
        Group: Integer;
        Done: Boolean;
    begin
        if Filter = '' then
            exit;
        Tokenize(Filter, Tokens, Quoted);
        if Tokens.Count() = 0 then
            Error(NotUnderstoodErr, Filter);
        i := 1;
        // Each comparison in a filter group of its own: groups are joined by and, so two
        // comparisons of one field (a window) do not replace each other.
        Group := 10;
        repeat
            if Tokens.Count() - i + 1 < 3 then
                Error(NotUnderstoodErr, Filter);
            if Quoted.Get(i) or Quoted.Get(i + 1) then
                Error(NotUnderstoodErr, Filter);
            Name := Tokens.Get(i);
            Op := Tokens.Get(i + 1);
            if not IsOperator(Op) then
                Error(NotUnderstoodErr, Filter);
            Group += 1;
            RecRef.FilterGroup(Group);
            if (Path = '/defaultDimensions') and (Name = 'parentType') then
                ParentTypeFilter(RecRef, Op, Tokens.Get(i + 2), Filter)
            else begin
                FieldNo := FieldFor(RecRef, Path, Name);
                if FieldNo = 0 then
                    Error(UnknownFieldErr, Name, Path);
                FldRef := RecRef.Field(FieldNo);
                Compare(FldRef, Op, Tokens.Get(i + 2), Quoted.Get(i + 2), Filter);
            end;
            i += 3;
            Done := i > Tokens.Count();
            if not Done then begin
                if Quoted.Get(i) or (Tokens.Get(i) <> 'and') then
                    Error(NotUnderstoodErr, Filter);
                i += 1;
            end;
        until Done;
        RecRef.FilterGroup(0);
    end;

    local procedure IsOperator(Op: Text): Boolean
    begin
        case Op of
            'eq', 'ne', 'gt', 'ge', 'lt', 'le':
                exit(true);
        end;
        exit(false);
    end;

    local procedure Compare(var FldRef: FieldRef; Op: Text; Literal: Text; IsQuoted: Boolean; Filter: Text)
    var
        Value: Variant;
        IntegerValue: Integer;
        BigValue: BigInteger;
        DecimalValue: Decimal;
        DateValue: Date;
        DateTimeValue: DateTime;
        BooleanValue: Boolean;
        GuidValue: Guid;
    begin
        case FldRef.Type of
            FieldType::Code:
                Value := UpperCase(Literal);
            FieldType::Text:
                Value := Literal;
            FieldType::Integer:
                begin
                    if not Evaluate(IntegerValue, Literal, 9) then
                        Error(BadValueErr, Literal, Filter);
                    Value := IntegerValue;
                end;
            FieldType::BigInteger:
                begin
                    if not Evaluate(BigValue, Literal, 9) then
                        Error(BadValueErr, Literal, Filter);
                    Value := BigValue;
                end;
            FieldType::Decimal:
                begin
                    if not Evaluate(DecimalValue, Literal, 9) then
                        Error(BadValueErr, Literal, Filter);
                    Value := DecimalValue;
                end;
            FieldType::Date:
                begin
                    if not Evaluate(DateValue, Literal, 9) then
                        Error(BadValueErr, Literal, Filter);
                    Value := DateValue;
                end;
            FieldType::DateTime:
                begin
                    if not Evaluate(DateTimeValue, Literal, 9) then
                        Error(BadValueErr, Literal, Filter);
                    Value := DateTimeValue;
                end;
            FieldType::Boolean:
                begin
                    if not Evaluate(BooleanValue, Literal, 9) then
                        Error(BadValueErr, Literal, Filter);
                    Value := BooleanValue;
                end;
            FieldType::Guid:
                begin
                    if not Evaluate(GuidValue, Literal) then
                        Error(BadValueErr, Literal, Filter);
                    Value := GuidValue;
                end;
            FieldType::Option:
                begin
                    IntegerValue := Ordinal(FldRef, Decode(Literal));
                    if IntegerValue < 0 then
                        Error(BadValueErr, Literal, Filter);
                    Value := IntegerValue;
                end;
            else
                Error(NotUnderstoodErr, Filter);
        end;
        if (FldRef.Type in [FieldType::Code, FieldType::Text]) <> IsQuoted then
            Error(BadValueErr, Literal, Filter);

        case Op of
            'eq':
                FldRef.SetRange(Value);
            'ne':
                FldRef.SetFilter('<>%1', Value);
            'gt':
                FldRef.SetFilter('>%1', Value);
            'ge':
                FldRef.SetFilter('>=%1', Value);
            'lt':
                FldRef.SetFilter('<%1', Value);
            'le':
                FldRef.SetFilter('<=%1', Value);
        end;
    end;

    // Business Central lists every master record's default dimensions in one collection; the zone
    // read asks for customers' only.
    local procedure ParentTypeFilter(var RecRef: RecordRef; Op: Text; Literal: Text; Filter: Text)
    var
        DefaultDimension: Record "Default Dimension";
        TableId: Integer;
    begin
        if Op <> 'eq' then
            Error(NotUnderstoodErr, Filter);
        case Literal of
            'Customer':
                TableId := Database::Customer;
            'Vendor':
                TableId := Database::Vendor;
            'Item':
                TableId := Database::Item;
            else
                TableId := -1;
        end;
        RecRef.Field(DefaultDimension.FieldNo("Table ID")).SetRange(TableId);
    end;

    // The API's names for the fields a filter or an order may name. A name not here is refused,
    // never guessed at.
    procedure FieldFor(var RecRef: RecordRef; Path: Text; Name: Text): Integer
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        Entry: Record "Item Ledger Entry";
        Dimension: Record Dimension;
        DefaultDimension: Record "Default Dimension";
        Salesperson: Record "Salesperson/Purchaser";
    begin
        case Name of
            'id':
                exit(RecRef.SystemIdNo());
            'lastModifiedDateTime':
                exit(RecRef.SystemModifiedAtNo());
        end;
        case Path of
            '/customers':
                case Name of
                    'number':
                        exit(Customer.FieldNo("No."));
                    'displayName':
                        exit(Customer.FieldNo(Name));
                    'email':
                        exit(Customer.FieldNo("E-Mail"));
                    'phoneNumber':
                        exit(Customer.FieldNo("Phone No."));
                    'taxRegistrationNumber':
                        exit(Customer.FieldNo("VAT Registration No."));
                end;
            '/contacts':
                case Name of
                    'number':
                        exit(Contact.FieldNo("No."));
                    'displayName':
                        exit(Contact.FieldNo(Name));
                    'email':
                        exit(Contact.FieldNo("E-Mail"));
                    'type':
                        exit(Contact.FieldNo(Type));
                    'companyNumber':
                        exit(Contact.FieldNo("Company No."));
                end;
            '/items':
                case Name of
                    'number':
                        exit(Item.FieldNo("No."));
                    'displayName':
                        exit(Item.FieldNo(Description));
                end;
            '/salesOrders', '/salesQuotes':
                case Name of
                    'number':
                        exit(SalesHeader.FieldNo("No."));
                    'externalDocumentNumber':
                        exit(SalesHeader.FieldNo("External Document No."));
                    'customerNumber':
                        exit(SalesHeader.FieldNo("Sell-to Customer No."));
                    'orderDate':
                        exit(SalesHeader.FieldNo("Order Date"));
                    'documentDate':
                        exit(SalesHeader.FieldNo("Document Date"));
                end;
            '/itemLedgerEntries':
                case Name of
                    'entryNumber':
                        exit(Entry.FieldNo("Entry No."));
                    'entryType':
                        exit(Entry.FieldNo("Entry Type"));
                    'postingDate':
                        exit(Entry.FieldNo("Posting Date"));
                    'itemNumber':
                        exit(Entry.FieldNo("Item No."));
                    'sourceNumber':
                        exit(Entry.FieldNo("Source No."));
                    'documentNumber':
                        exit(Entry.FieldNo("Document No."));
                    'documentType':
                        exit(Entry.FieldNo("Document Type"));
                end;
            '/dimensions':
                if Name = 'code' then
                    exit(Dimension.FieldNo(Code));
            '/defaultDimensions':
                case Name of
                    'dimensionCode':
                        exit(DefaultDimension.FieldNo("Dimension Code"));
                    'dimensionValueCode':
                        exit(DefaultDimension.FieldNo("Dimension Value Code"));
                end;
            '/salespeoplePurchasers':
                if Name = 'code' then
                    exit(Salesperson.FieldNo(Code));
        end;
        exit(0);
    end;

    local procedure Tokenize(Filter: Text; var Tokens: List of [Text]; var Quoted: List of [Boolean])
    var
        Word: Text;
        i: Integer;
        Closed: Boolean;
    begin
        i := 1;
        while i <= StrLen(Filter) do
            case Filter[i] of
                ' ':
                    i += 1;
                '''':
                    begin
                        // Inside quotes a quote is written twice, as OData has it.
                        Word := '';
                        Closed := false;
                        i += 1;
                        while (i <= StrLen(Filter)) and not Closed do
                            if Filter[i] = '''' then begin
                                if (i < StrLen(Filter)) and (Filter[i + 1] = '''') then begin
                                    Word += '''';
                                    i += 2;
                                end else begin
                                    Closed := true;
                                    i += 1;
                                end;
                            end else begin
                                Word += Format(Filter[i]);
                                i += 1;
                            end;
                        if not Closed then
                            Error(NotUnderstoodErr, Filter);
                        Tokens.Add(Word);
                        Quoted.Add(true);
                    end;
                else begin
                    Word := '';
                    while (i <= StrLen(Filter)) and (Filter[i] <> ' ') do begin
                        if Filter[i] in ['(', ')', ''''] then
                            Error(NotUnderstoodErr, Filter);
                        Word += Format(Filter[i]);
                        i += 1;
                    end;
                    Tokens.Add(Word);
                    Quoted.Add(false);
                end;
            end;
    end;

    // ---------- the records ----------

    procedure RecordJson(var RecRef: RecordRef; Path: Text; Expand: Text; Select: Text): JsonObject
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        Entry: Record "Item Ledger Entry";
        Dimension: Record Dimension;
        DefaultDimension: Record "Default Dimension";
        Salesperson: Record "Salesperson/Purchaser";
        CompanyInformation: Record "Company Information";
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    exit(Selected(CustomerJson(Customer, Has(Expand, 'contactsInformation')), Select));
                end;
            Database::Contact:
                begin
                    RecRef.SetTable(Contact);
                    exit(Selected(ContactJson(Contact), Select));
                end;
            Database::Item:
                begin
                    RecRef.SetTable(Item);
                    exit(Selected(ItemJson(Item, Wants(Select, 'inventory')), Select));
                end;
            Database::"Sales Header":
                begin
                    RecRef.SetTable(SalesHeader);
                    exit(Selected(DocumentJson(SalesHeader, Path, Expand, Wants(Select, 'totalAmountIncludingTax')), Select));
                end;
            Database::"Item Ledger Entry":
                begin
                    RecRef.SetTable(Entry);
                    exit(Selected(LedgerJson(Entry, Wants(Select, 'salesAmountActual')), Select));
                end;
            Database::Dimension:
                begin
                    RecRef.SetTable(Dimension);
                    exit(Selected(DimensionJson(Dimension, Has(Expand, 'dimensionValues')), Select));
                end;
            Database::"Default Dimension":
                begin
                    RecRef.SetTable(DefaultDimension);
                    exit(Selected(DefaultDimensionJson(DefaultDimension), Select));
                end;
            Database::"Salesperson/Purchaser":
                begin
                    RecRef.SetTable(Salesperson);
                    exit(Selected(SalespersonJson(Salesperson), Select));
                end;
            Database::"Company Information":
                begin
                    RecRef.SetTable(CompanyInformation);
                    exit(Selected(CompanyInformationJson(CompanyInformation), Select));
                end;
        end;
        Error(UnknownPathErr, Path);
    end;

    procedure CustomerJson(Customer: Record Customer; WithContacts: Boolean) Json: JsonObject
    begin
        Json.Add('@odata.etag', ETag(Customer.SystemRowVersion));
        Json.Add('id', IdText(Customer.SystemId));
        Json.Add('number', Customer."No.");
        Json.Add('displayName', Customer.Name);
        Json.Add('type', EnumText(Customer, Customer.FieldNo("Contact Type")));
        Json.Add('addressLine1', Customer.Address);
        Json.Add('addressLine2', Customer."Address 2");
        Json.Add('city', Customer.City);
        Json.Add('state', Customer.County);
        Json.Add('country', Customer."Country/Region Code");
        Json.Add('postalCode', Customer."Post Code");
        Json.Add('phoneNumber', Customer."Phone No.");
        Json.Add('email', Customer."E-Mail");
        Json.Add('website', Customer."Home Page");
        Json.Add('taxRegistrationNumber', Customer."VAT Registration No.");
        Json.Add('currencyCode', Customer."Currency Code");
        // An enum whose "not blocked" is a single space: _x0020_, as the first real pull met it.
        Json.Add('blocked', EnumText(Customer, Customer.FieldNo(Blocked)));
        Json.Add('salespersonCode', Customer."Salesperson Code");
        Json.Add('lastModifiedDateTime', Stamp(Customer.SystemModifiedAt));
        if WithContacts then
            Json.Add('contactsInformation', CustomerContacts(Customer));
    end;

    // Customer -> its company contact, through the business relation -> every contact of that
    // company, the company contact itself included. The CRM reads the company contact's number
    // from the Company entry (CRM-247).
    local procedure CustomerContacts(Customer: Record Customer) List: JsonArray
    var
        Relation: Record "Contact Business Relation";
        Contact: Record Contact;
    begin
        Relation.SetRange("Link to Table", Relation."Link to Table"::Customer);
        Relation.SetRange("No.", Customer."No.");
        if not Relation.FindFirst() then
            exit;
        Contact.SetRange("Company No.", Relation."Contact No.");
        if Contact.FindSet() then
            repeat
                List.Add(ContactLink(Contact, Customer));
            until Contact.Next() = 0;
    end;

    local procedure ContactLink(Contact: Record Contact; Customer: Record Customer) Json: JsonObject
    begin
        Json.Add('contactId', IdText(Contact.SystemId));
        Json.Add('contactNumber', Contact."No.");
        Json.Add('contactName', Contact.Name);
        Json.Add('contactType', EnumText(Contact, Contact.FieldNo(Type)));
        Json.Add('relatedId', IdText(Customer.SystemId));
        Json.Add('relatedType', 'Customer');
    end;

    procedure ContactJson(Contact: Record Contact) Json: JsonObject
    begin
        Json.Add('@odata.etag', ETag(Contact.SystemRowVersion));
        Json.Add('id', IdText(Contact.SystemId));
        Json.Add('number', Contact."No.");
        Json.Add('type', EnumText(Contact, Contact.FieldNo(Type)));
        Json.Add('displayName', Contact.Name);
        Json.Add('jobTitle', Contact."Job Title");
        Json.Add('companyNumber', Contact."Company No.");
        Json.Add('companyName', Contact."Company Name");
        Json.Add('phoneNumber', Contact."Phone No.");
        Json.Add('mobilePhoneNumber', Contact."Mobile Phone No.");
        Json.Add('email', Contact."E-Mail");
        Json.Add('lastModifiedDateTime', Stamp(Contact.SystemModifiedAt));
    end;

    // Inventory is a sum over the ledger: computed only when the read wants it, not for the ids of
    // a sweep.
    procedure ItemJson(Item: Record Item; WithInventory: Boolean) Json: JsonObject
    begin
        if WithInventory then
            Item.CalcFields(Inventory);
        Json.Add('@odata.etag', ETag(Item.SystemRowVersion));
        Json.Add('id', IdText(Item.SystemId));
        Json.Add('number', Item."No.");
        Json.Add('displayName', Item.Description);
        // Non-Inventory is Non_x002D_Inventory, on the way in as on the way out (GER-181).
        Json.Add('type', EnumText(Item, Item.FieldNo(Type)));
        Json.Add('itemCategoryCode', Item."Item Category Code");
        Json.Add('blocked', Item.Blocked);
        Json.Add('gtin', Item.GTIN);
        Json.Add('inventory', Item.Inventory);
        Json.Add('unitPrice', Item."Unit Price");
        Json.Add('unitCost', Item."Unit Cost");
        Json.Add('baseUnitOfMeasureCode', Item."Base Unit of Measure");
        Json.Add('generalProductPostingGroupCode', Item."Gen. Prod. Posting Group");
        Json.Add('inventoryPostingGroupCode', Item."Inventory Posting Group");
        Json.Add('taxGroupCode', Item."Tax Group Code");
        Json.Add('lastModifiedDateTime', Stamp(Item.SystemModifiedAt));
    end;

    // An order and a quote: the same header, two dates named differently, lines under each.
    procedure DocumentJson(SalesHeader: Record "Sales Header"; Path: Text; Expand: Text; WithTotals: Boolean) Json: JsonObject
    var
        Customer: Record Customer;
        IsQuote: Boolean;
    begin
        IsQuote := SalesHeader."Document Type" = SalesHeader."Document Type"::Quote;
        if WithTotals then
            SalesHeader.CalcFields(Amount, "Amount Including VAT");
        Json.Add('@odata.etag', ETag(SalesHeader.SystemRowVersion));
        Json.Add('id', IdText(SalesHeader.SystemId));
        Json.Add('number', SalesHeader."No.");
        Json.Add('externalDocumentNumber', SalesHeader."External Document No.");
        if IsQuote then begin
            Json.Add('documentDate', DateText(SalesHeader."Document Date"));
            Json.Add('validUntilDate', DateText(SalesHeader."Quote Valid Until Date"));
        end else begin
            Json.Add('orderDate', DateText(SalesHeader."Order Date"));
            Json.Add('requestedDeliveryDate', DateText(SalesHeader."Requested Delivery Date"));
        end;
        if Customer.Get(SalesHeader."Sell-to Customer No.") then
            Json.Add('customerId', IdText(Customer.SystemId));
        Json.Add('customerNumber', SalesHeader."Sell-to Customer No.");
        Json.Add('customerName', SalesHeader."Sell-to Customer Name");
        // Blank is the company's own currency, as the API leaves it (CRM-285).
        Json.Add('currencyCode', SalesHeader."Currency Code");
        Json.Add('status', DocumentStatus(SalesHeader));
        Json.Add('totalAmountExcludingTax', SalesHeader.Amount);
        Json.Add('totalTaxAmount', SalesHeader."Amount Including VAT" - SalesHeader.Amount);
        Json.Add('totalAmountIncludingTax', SalesHeader."Amount Including VAT");
        Json.Add('lastModifiedDateTime', Stamp(SalesHeader.SystemModifiedAt));
        if IsQuote and Has(Expand, 'salesQuoteLines') then
            Json.Add('salesQuoteLines', DocumentLines(SalesHeader));
        if (not IsQuote) and Has(Expand, 'salesOrderLines') then
            Json.Add('salesOrderLines', DocumentLines(SalesHeader));
    end;

    // The API's names for the header's status. Its Open is a released document waiting on a
    // prepayment; an open document is Draft.
    local procedure DocumentStatus(SalesHeader: Record "Sales Header"): Text
    begin
        case SalesHeader.Status of
            SalesHeader.Status::Open:
                exit('Draft');
            SalesHeader.Status::Released:
                exit('Released');
            SalesHeader.Status::"Pending Approval":
                exit('In_x0020_Review');
            SalesHeader.Status::"Pending Prepayment":
                exit('Open');
        end;
        exit(EnumText(SalesHeader, SalesHeader.FieldNo(Status)));
    end;

    procedure DocumentLines(SalesHeader: Record "Sales Header") List: JsonArray
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                List.Add(LineJson(SalesHeader, SalesLine));
            until SalesLine.Next() = 0;
    end;

    local procedure LineJson(SalesHeader: Record "Sales Header"; SalesLine: Record "Sales Line") Json: JsonObject
    var
        Item: Record Item;
    begin
        Json.Add('@odata.etag', ETag(SalesLine.SystemRowVersion));
        Json.Add('id', IdText(SalesLine.SystemId));
        Json.Add('documentId', IdText(SalesHeader.SystemId));
        Json.Add('sequence', SalesLine."Line No.");
        if (SalesLine.Type = SalesLine.Type::Item) and Item.Get(SalesLine."No.") then
            Json.Add('itemId', IdText(Item.SystemId));
        Json.Add('lineType', LineType(SalesLine));
        Json.Add('lineObjectNumber', SalesLine."No.");
        Json.Add('description', SalesLine.Description);
        Json.Add('unitOfMeasureCode', SalesLine."Unit of Measure Code");
        Json.Add('quantity', SalesLine.Quantity);
        Json.Add('unitPrice', SalesLine."Unit Price");
        Json.Add('discountPercent', SalesLine."Line Discount %");
        Json.Add('taxPercent', SalesLine."VAT %");
        Json.Add('netAmount', SalesLine.Amount);
    end;

    local procedure LineType(SalesLine: Record "Sales Line"): Text
    begin
        case SalesLine.Type of
            SalesLine.Type::" ":
                exit('Comment');
            SalesLine.Type::Item:
                exit('Item');
            SalesLine.Type::"G/L Account":
                exit('Account');
            SalesLine.Type::Resource:
                exit('Resource');
            SalesLine.Type::"Fixed Asset":
                exit('Fixed_x0020_Asset');
            SalesLine.Type::"Charge (Item)":
                exit('Charge');
        end;
        exit(EnumText(SalesLine, SalesLine.FieldNo(Type)));
    end;

    // The amounts are sums over value entries: computed only when the read wants them.
    procedure LedgerJson(Entry: Record "Item Ledger Entry"; WithAmounts: Boolean) Json: JsonObject
    begin
        if WithAmounts then
            Entry.CalcFields("Sales Amount (Actual)", "Cost Amount (Actual)");
        Json.Add('@odata.etag', ETag(Entry.SystemRowVersion));
        Json.Add('id', IdText(Entry.SystemId));
        Json.Add('entryNumber', Entry."Entry No.");
        Json.Add('itemNumber', Entry."Item No.");
        Json.Add('postingDate', DateText(Entry."Posting Date"));
        Json.Add('entryType', EnumText(Entry, Entry.FieldNo("Entry Type")));
        Json.Add('sourceNumber', Entry."Source No.");
        Json.Add('sourceType', EnumText(Entry, Entry.FieldNo("Source Type")));
        Json.Add('documentNumber', Entry."Document No.");
        // Sales_x0020_Shipment: compared with the plain name, every page of a real ledger was
        // refused once (GER-180).
        Json.Add('documentType', EnumText(Entry, Entry.FieldNo("Document Type")));
        Json.Add('description', Entry.Description);
        Json.Add('quantity', Entry.Quantity);
        Json.Add('salesAmountActual', Entry."Sales Amount (Actual)");
        Json.Add('costAmountActual', Entry."Cost Amount (Actual)");
        Json.Add('lastModifiedDateTime', Stamp(Entry.SystemModifiedAt));
    end;

    procedure DimensionJson(Dimension: Record Dimension; WithValues: Boolean) Json: JsonObject
    var
        DimensionValue: Record "Dimension Value";
        Values: JsonArray;
    begin
        Json.Add('@odata.etag', ETag(Dimension.SystemRowVersion));
        Json.Add('id', IdText(Dimension.SystemId));
        Json.Add('code', Dimension.Code);
        Json.Add('displayName', Dimension.Name);
        Json.Add('lastModifiedDateTime', Stamp(Dimension.SystemModifiedAt));
        if not WithValues then
            exit;
        DimensionValue.SetRange("Dimension Code", Dimension.Code);
        if DimensionValue.FindSet() then
            repeat
                Values.Add(DimensionValueJson(Dimension, DimensionValue));
            until DimensionValue.Next() = 0;
        Json.Add('dimensionValues', Values);
    end;

    local procedure DimensionValueJson(Dimension: Record Dimension; DimensionValue: Record "Dimension Value") Json: JsonObject
    begin
        Json.Add('@odata.etag', ETag(DimensionValue.SystemRowVersion));
        Json.Add('id', IdText(DimensionValue.SystemId));
        Json.Add('code', DimensionValue.Code);
        Json.Add('dimensionId', IdText(Dimension.SystemId));
        Json.Add('displayName', DimensionValue.Name);
        Json.Add('lastModifiedDateTime', Stamp(DimensionValue.SystemModifiedAt));
    end;

    procedure DefaultDimensionJson(DefaultDimension: Record "Default Dimension") Json: JsonObject
    var
        Customer: Record Customer;
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
    begin
        Json.Add('@odata.etag', ETag(DefaultDimension.SystemRowVersion));
        Json.Add('id', IdText(DefaultDimension.SystemId));
        case DefaultDimension."Table ID" of
            Database::Customer:
                begin
                    Json.Add('parentType', 'Customer');
                    if Customer.Get(DefaultDimension."No.") then
                        Json.Add('parentId', IdText(Customer.SystemId));
                end;
            Database::Vendor:
                Json.Add('parentType', 'Vendor');
            Database::Item:
                Json.Add('parentType', 'Item');
        end;
        if Dimension.Get(DefaultDimension."Dimension Code") then
            Json.Add('dimensionId', IdText(Dimension.SystemId));
        Json.Add('dimensionCode', DefaultDimension."Dimension Code");
        if DimensionValue.Get(DefaultDimension."Dimension Code", DefaultDimension."Dimension Value Code") then
            Json.Add('dimensionValueId', IdText(DimensionValue.SystemId));
        Json.Add('dimensionValueCode', DefaultDimension."Dimension Value Code");
        Json.Add('lastModifiedDateTime', Stamp(DefaultDimension.SystemModifiedAt));
    end;

    procedure SalespersonJson(Salesperson: Record "Salesperson/Purchaser") Json: JsonObject
    begin
        Json.Add('@odata.etag', ETag(Salesperson.SystemRowVersion));
        Json.Add('id', IdText(Salesperson.SystemId));
        Json.Add('code', Salesperson.Code);
        Json.Add('displayName', Salesperson.Name);
        Json.Add('email', Salesperson."E-Mail");
        Json.Add('jobTitle', Salesperson."Job Title");
        Json.Add('blocked', Salesperson.Blocked);
        Json.Add('lastModifiedDateTime', Stamp(Salesperson.SystemModifiedAt));
    end;

    // The API's companyInformation.currencyCode is the books' currency, General Ledger Setup's LCY
    // Code - what every amount without a code is in (CRM-285).
    procedure CompanyInformationJson(CompanyInformation: Record "Company Information") Json: JsonObject
    var
        GLSetup: Record "General Ledger Setup";
    begin
        if GLSetup.Get() then;
        Json.Add('@odata.etag', ETag(CompanyInformation.SystemRowVersion));
        Json.Add('id', IdText(CompanyInformation.SystemId));
        Json.Add('displayName', CompanyInformation.Name);
        Json.Add('currencyCode', GLSetup."LCY Code");
        Json.Add('lastModifiedDateTime', Stamp(CompanyInformation.SystemModifiedAt));
    end;

    // ---------- values ----------

    // The row's version, in the weak-validator form the API uses. Not the API's own etag text: the
    // CRM only compares an etag with the next one this extension sends, and checks it back on a
    // PATCH (If-Match), which this extension does too.
    procedure ETag(RowVersion: BigInteger): Text
    begin
        exit('W/"' + Format(RowVersion, 0, 9) + '"');
    end;

    procedure IdText(Id: Guid): Text
    begin
        exit(LowerCase(DelChr(Format(Id), '=', '{}')));
    end;

    local procedure Stamp(Value: DateTime): Text
    begin
        if Value = 0DT then
            exit('');
        exit(Format(Value, 0, 9));
    end;

    local procedure DateText(Value: Date): Text
    begin
        if Value = 0D then
            exit('0001-01-01');
        exit(Format(Value, 0, 9));
    end;

    // An enum's name as the API writes it, whatever language the session's captions are in.
    procedure EnumText(Rec: Variant; FieldNo: Integer): Text
    var
        RecRef: RecordRef;
        FldRef: FieldRef;
    begin
        RecRef.GetTable(Rec);
        FldRef := RecRef.Field(FieldNo);
        exit(Encode(EnumName(FldRef)));
    end;

    procedure EnumName(var FldRef: FieldRef): Text
    var
        Current: Integer;
        i: Integer;
    begin
        Current := FldRef.Value;
        for i := 1 to FldRef.EnumValueCount() do
            if FldRef.GetEnumValueOrdinal(i) = Current then
                exit(FldRef.GetEnumValueName(i));
        exit('');
    end;

    // The ordinal of an enum's name, or -1.
    procedure Ordinal(var FldRef: FieldRef; Name: Text): Integer
    var
        i: Integer;
    begin
        for i := 1 to FldRef.EnumValueCount() do
            if FldRef.GetEnumValueName(i) = Name then
                exit(FldRef.GetEnumValueOrdinal(i));
        exit(-1);
    end;

    // Business Central's API writes a character a name cannot hold as _xHHHH_: a space _x0020_,
    // a hyphen _x002D_.
    procedure Encode(Name: Text) Result: Text
    var
        i: Integer;
    begin
        for i := 1 to StrLen(Name) do
            if Name[i] in ['A' .. 'Z', 'a' .. 'z', '0' .. '9', '_'] then
                Result += Format(Name[i])
            else
                Result += '_x' + Hex4(Name[i]) + '_';
    end;

    procedure Decode(Encoded: Text) Result: Text
    var
        CharCode: Integer;
        i: Integer;
        c: Char;
    begin
        i := 1;
        while i <= StrLen(Encoded) do begin
            CharCode := -1;
            if (i + 6 <= StrLen(Encoded)) and (Encoded[i] = '_') and (Encoded[i + 1] = 'x') and (Encoded[i + 6] = '_') then
                CharCode := HexValue(CopyStr(Encoded, i + 2, 4));
            if CharCode > 0 then begin
                c := CharCode;
                Result += Format(c);
                i += 7;
            end else begin
                Result += Format(Encoded[i]);
                i += 1;
            end;
        end;
    end;

    local procedure Hex4(c: Char) Result: Text
    var
        Value: Integer;
        i: Integer;
    begin
        Value := c;
        for i := 1 to 4 do begin
            Result := CopyStr(HexDigitsTok, (Value mod 16) + 1, 1) + Result;
            Value := Value div 16;
        end;
    end;

    local procedure HexValue(Digits: Text): Integer
    var
        Value: Integer;
        Digit: Integer;
        i: Integer;
    begin
        for i := 1 to StrLen(Digits) do begin
            Digit := StrPos(HexDigitsTok, UpperCase(CopyStr(Digits, i, 1))) - 1;
            if Digit < 0 then
                exit(-1);
            Value := Value * 16 + Digit;
        end;
        exit(Value);
    end;

    // ---------- the work ----------

    procedure TextOf(Json: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Json.Get(Name, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    procedure IntegerOf(Json: JsonObject; Name: Text): Integer
    var
        Value: Integer;
    begin
        if Evaluate(Value, TextOf(Json, Name), 9) then
            exit(Value);
        exit(0);
    end;

    local procedure Has(List: Text; Name: Text): Boolean
    begin
        exit(StrPos(',' + DelChr(List, '=', ' ') + ',', ',' + Name + ',') > 0);
    end;

    // No select is every field.
    local procedure Wants(Select: Text; Name: Text): Boolean
    begin
        exit((Select = '') or Has(Select, Name));
    end;

    // What $select keeps: the fields it names, and the etag, which the API sends with any select.
    local procedure Selected(Json: JsonObject; Select: Text) Kept: JsonObject
    var
        Token: JsonToken;
        Name: Text;
    begin
        if Select = '' then
            exit(Json);
        foreach Name in Json.Keys() do
            if (Name = '@odata.etag') or Has(Select, Name) then begin
                Json.Get(Name, Token);
                Kept.Add(Name, Token);
            end;
    end;

    var
        SortingTok: Label 'SORTING("%1")', Locked = true;
        HexDigitsTok: Label '0123456789ABCDEF', Locked = true;
        UnknownPathErr: Label 'The extension does not read %1.', Comment = '%1 is the API path.';
        UnknownFieldErr: Label 'The extension cannot filter on %1 in %2.', Comment = '%1 is the field, %2 the API path.';
        UnknownOrderErr: Label 'The extension cannot order by %1 in %2.', Comment = '%1 is the field, %2 the API path.';
        NotUnderstoodErr: Label 'The filter %1 is not understood: <field> eq|ne|gt|ge|lt|le <value>, joined by and.', Comment = '%1 is the filter.';
        BadValueErr: Label '%1 is not a value for its field in the filter %2.', Comment = '%1 is the value, %2 the filter.';
        NotFoundErr: Label '%1 is not there.', Comment = '%1 is the API path with its id.';
}
