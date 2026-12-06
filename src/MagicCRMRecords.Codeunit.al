// A record of Business Central's in the JSON its API v2.0 would have sent.
//
// Postgres already knows what each field of that shape means: the per-record functions that apply a
// page (erp_apply_customer, erp_apply_item, ...) read the API's field names, its enum encoding (a
// space as _x0020_) and its shapes - contactsInformation under a customer, salesOrderLines under an
// order (docs/erp-sync.md#what-is-synced). So the readers and the writers build every record here, in
// that shape. Rejected: a shape of the extension's own, which Postgres would have had to learn beside
// the API's (PRD 0036, the owner's decision on the wire vocabulary).
//
// PRD 0035's filter parser, path router and SetView sort lived here too. They went with PRD 0036:
// the extension now decides what to read (codeunit Magic CRM Readers) instead of answering an OData
// request Postgres composed.
codeunit 80113 "Magic CRM Records"
{
    Access = Internal;

    // ---------- the records ----------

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
        // A plain field, in the company's own currency: a change modifies the customer (PRD 0038).
        Json.Add('creditLimit', Customer."Credit Limit (LCY)");
        Json.Add('lastModifiedDateTime', Stamp(Customer.SystemModifiedAt));
        if WithContacts then
            Json.Add('contactsInformation', CustomerContacts(Customer));
    end;

    // Customer -> its company contact, through the business relation -> every contact of that
    // company, the company contact itself included. The CRM reads the company contact's number
    // from the Company entry (CRM-247).
    local procedure CustomerContacts(Customer: Record Customer) List: JsonArray
    var
        Contact: Record Contact;
        CompanyNo: Code[20];
    begin
        CompanyNo := CompanyContactOf(Customer."No.");
        if CompanyNo = '' then
            exit;
        Contact.SetRange("Company No.", CompanyNo);
        if Contact.FindSet() then
            repeat
                List.Add(ContactLink(Contact, Customer));
            until Contact.Next() = 0;
    end;

    // The company contact a customer is, through Contact Business Relation. Blank when Marketing
    // Setup makes no contacts for customers.
    procedure CompanyContactOf(CustomerNo: Code[20]): Code[20]
    var
        Relation: Record "Contact Business Relation";
    begin
        if CustomerNo = '' then
            exit('');
        Relation.SetRange("Link to Table", Relation."Link to Table"::Customer);
        Relation.SetRange("No.", CustomerNo);
        if Relation.FindFirst() then
            exit(Relation."Contact No.");
        exit('');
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

    // Inventory is a sum over the ledger: computed for a read and a write's answer, which both want it.
    procedure ItemJson(Item: Record Item) Json: JsonObject
    begin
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

    // An order and a quote: the same header, two dates named differently, lines under each
    // (salesOrderLines, salesQuoteLines).
    procedure DocumentJson(SalesHeader: Record "Sales Header"; WithLines: Boolean) Json: JsonObject
    var
        Customer: Record Customer;
        IsQuote: Boolean;
    begin
        IsQuote := SalesHeader."Document Type" = SalesHeader."Document Type"::Quote;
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
        // The document's own salesperson, not the customer's: BC fills it from the customer but it can be
        // changed per document, and a member's view of orders follows it (CRM-508, PRD 0040).
        Json.Add('salespersonCode', SalesHeader."Salesperson Code");
        // Blank is the company's own currency, as the API leaves it (CRM-285).
        Json.Add('currencyCode', SalesHeader."Currency Code");
        Json.Add('status', DocumentStatus(SalesHeader));
        Json.Add('totalAmountExcludingTax', SalesHeader.Amount);
        Json.Add('totalTaxAmount', SalesHeader."Amount Including VAT" - SalesHeader.Amount);
        Json.Add('totalAmountIncludingTax', SalesHeader."Amount Including VAT");
        Json.Add('lastModifiedDateTime', Stamp(SalesHeader.SystemModifiedAt));
        if not WithLines then
            exit;
        if IsQuote then
            Json.Add('salesQuoteLines', DocumentLines(SalesHeader))
        else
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

    local procedure DocumentLines(SalesHeader: Record "Sales Header") List: JsonArray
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

    // The amounts are sums over value entries.
    procedure LedgerJson(Entry: Record "Item Ledger Entry") Json: JsonObject
    begin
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

    // An open entry of what a customer owes (PRD 0038). The amounts are FlowFields over Detailed Cust.
    // Ledg. Entry: Remaining Amount in the entry's currency, Remaining Amt. (LCY) in the company's,
    // the one balances add up in. A blank Currency Code is the company's own.
    procedure CustomerEntryJson(Entry: Record "Cust. Ledger Entry") Json: JsonObject
    begin
        Entry.CalcFields(Amount, "Remaining Amount", "Remaining Amt. (LCY)");
        Json.Add('@odata.etag', ETag(Entry.SystemRowVersion));
        Json.Add('id', IdText(Entry.SystemId));
        Json.Add('entryNumber', Entry."Entry No.");
        Json.Add('customerNumber', Entry."Customer No.");
        Json.Add('postingDate', DateText(Entry."Posting Date"));
        Json.Add('dueDate', DateText(Entry."Due Date"));
        // Credit_x0020_Memo, as the API writes an enum value with a space; " " is none.
        Json.Add('documentType', EnumText(Entry, Entry.FieldNo("Document Type")));
        Json.Add('documentNumber', Entry."Document No.");
        Json.Add('description', Entry.Description);
        Json.Add('currencyCode', Entry."Currency Code");
        Json.Add('amount', Entry.Amount);
        Json.Add('remainingAmount', Entry."Remaining Amount");
        Json.Add('remainingAmountLocal', Entry."Remaining Amt. (LCY)");
        Json.Add('lastModifiedDateTime', Stamp(Entry.SystemModifiedAt));
    end;

    procedure DimensionJson(Dimension: Record Dimension) Json: JsonObject
    var
        DimensionValue: Record "Dimension Value";
        Values: JsonArray;
    begin
        Json.Add('@odata.etag', ETag(Dimension.SystemRowVersion));
        Json.Add('id', IdText(Dimension.SystemId));
        Json.Add('code', Dimension.Code);
        Json.Add('displayName', Dimension.Name);
        Json.Add('lastModifiedDateTime', Stamp(Dimension.SystemModifiedAt));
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
    // CRM only compares an etag with the next one this extension sends, and hands it back on an
    // update (if_match), which the extension checks before it writes.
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

    // ---------- JSON ----------

    // A field's text; blank when it is missing, null or not a value.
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

    procedure ObjectOf(Json: JsonObject; Name: Text) Value: JsonObject
    var
        Token: JsonToken;
    begin
        if Json.Get(Name, Token) then
            if Token.IsObject() then
                Value := Token.AsObject();
    end;

    procedure ArrayOf(Json: JsonObject; Name: Text) Value: JsonArray
    var
        Token: JsonToken;
    begin
        if Json.Get(Name, Token) then
            if Token.IsArray() then
                Value := Token.AsArray();
    end;

    var
        HexDigitsTok: Label '0123456789ABCDEF', Locked = true;
}
