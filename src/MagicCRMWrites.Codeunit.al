// What a write hands back: the record Business Central now holds, as the read of it would show it.
//
// Postgres sends the body it would have POSTed or PATCHed to the API. The extension validates the
// same fields on the same tables, in an order that lets Business Central's own triggers run as a
// person's edit would (country before post code, post code before city), and answers with the row.
// A body field it does not know is refused, as the API refuses one; it is never dropped quietly.
//
// What does not apply is refused with the status the API would have answered, because Postgres
// decides by it: 404 asks the sweep (CRM-316), 409 reads the record again before merging (0017 D21),
// anything else (400) is Business Central's refusal and is not retried.
codeunit 80114 "Magic CRM Writes"
{
    Access = Internal;

    procedure Write(Work: JsonObject; var Status: Integer): JsonObject
    var
        RecRef: RecordRef;
        Body: JsonObject;
        Token: JsonToken;
        Path: Text;
        Method: Text;
        IfMatch: Text;
    begin
        Status := 400;
        Path := Records.BasePath(Records.TextOf(Work, 'path'));
        Method := Records.TextOf(Work, 'method');
        if Work.Get('body', Token) then
            if Token.IsObject() then
                Body := Token.AsObject();

        if Path = '/salesQuotes' then begin
            // A quote is sent once, as it was approved (0017 D14). There is no update of one.
            if Method <> 'POST' then
                Error(NotWritableErr, Method, Path);
            exit(CreateQuote(Body, Status));
        end;
        if WriteOrder(Path).Count() = 0 then
            Error(NotWritableErr, Method, Path);
        RefuseUnknown(Path, Body);
        Records.Open(RecRef, Path);

        case Method of
            'POST':
                begin
                    RecRef.Init();
                    // The number first: blank, Insert(true) takes the next from the number series,
                    // as the API does. Given, Business Central checks the series allows it.
                    if Body.Contains('number') then
                        SetField(RecRef, Path, 'number', Body);
                    RecRef.Insert(true);
                    ApplyBody(RecRef, Path, Body);
                    RecRef.Modify(true);
                end;
            'PATCH':
                begin
                    if not Records.FindById(RecRef, Path, Records.TextOf(Work, 'external_id')) then begin
                        Status := 404;
                        Error(NotFoundErr, Records.TextOf(Work, 'path'));
                    end;
                    // Only if theirs is still the version the CRM last saw (0017 D21). An etag from
                    // the Go agent's days is the API's, never equal to this one: 409, the record is
                    // read again, and the next PATCH carries this extension's etag.
                    IfMatch := Records.TextOf(Work, 'if_match');
                    if (IfMatch <> '') and (IfMatch <> '*') and (IfMatch <> CurrentETag(RecRef, Path)) then begin
                        Status := 409;
                        Error(ChangedErr, Records.TextOf(Work, 'path'));
                    end;
                    ApplyBody(RecRef, Path, Body);
                    RecRef.Modify(true);
                end;
            else
                Error(NotWritableErr, Method, Path);
        end;

        RecRef.Get(RecRef.RecordId());
        Status := 0;
        exit(Records.RecordJson(RecRef, Path, '', ''));
    end;

    local procedure CurrentETag(var RecRef: RecordRef; Path: Text): Text
    var
        Json: JsonObject;
    begin
        Json := Records.RecordJson(RecRef, Path, '', 'id');
        exit(Records.TextOf(Json, '@odata.etag'));
    end;

    // Every field of the body but the number, in the order of WriteOrder.
    local procedure ApplyBody(var RecRef: RecordRef; Path: Text; Body: JsonObject)
    var
        Name: Text;
    begin
        foreach Name in WriteOrder(Path) do
            if (Name <> 'number') and Body.Contains(Name) then
                SetField(RecRef, Path, Name, Body);
    end;

    local procedure RefuseUnknown(Path: Text; Body: JsonObject)
    var
        Name: Text;
    begin
        foreach Name in Body.Keys() do
            if not WriteOrder(Path).Contains(Name) then
                Error(UnknownBodyFieldErr, Name, Path);
    end;

    // The fields a body may set, and the order they are validated in: the order a person fills
    // the card in. Country before post code and post code before city, because validating a post
    // code fills the city in.
    local procedure WriteOrder(Path: Text) Names: List of [Text]
    begin
        case Path of
            '/customers':
                begin
                    Names.Add('number');
                    Names.Add('displayName');
                    Names.Add('type');
                    Names.Add('addressLine1');
                    Names.Add('addressLine2');
                    Names.Add('country');
                    Names.Add('postalCode');
                    Names.Add('city');
                    Names.Add('state');
                    Names.Add('phoneNumber');
                    Names.Add('email');
                    Names.Add('website');
                    Names.Add('taxRegistrationNumber');
                    Names.Add('currencyCode');
                    Names.Add('salespersonCode');
                    Names.Add('blocked');
                end;
            '/contacts':
                begin
                    Names.Add('number');
                    Names.Add('type');
                    Names.Add('displayName');
                    Names.Add('jobTitle');
                    Names.Add('companyName');
                    Names.Add('phoneNumber');
                    Names.Add('mobilePhoneNumber');
                    Names.Add('email');
                end;
            '/items':
                begin
                    Names.Add('number');
                    Names.Add('displayName');
                    Names.Add('type');
                    Names.Add('itemCategoryCode');
                    Names.Add('blocked');
                    Names.Add('gtin');
                    // Validating the base unit creates the item's unit of measure: the item has to
                    // exist first, which is why the number goes in on its own and the rest after.
                    Names.Add('baseUnitOfMeasureCode');
                    Names.Add('unitPrice');
                    Names.Add('unitCost');
                    Names.Add('generalProductPostingGroupCode');
                    Names.Add('inventoryPostingGroupCode');
                    Names.Add('taxGroupCode');
                end;
        end;
    end;

    local procedure FieldOf(Path: Text; Name: Text): Integer
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Item: Record Item;
    begin
        case Path of
            '/customers':
                case Name of
                    'number':
                        exit(Customer.FieldNo("No."));
                    'displayName':
                        exit(Customer.FieldNo(Name));
                    'type':
                        exit(Customer.FieldNo("Contact Type"));
                    'addressLine1':
                        exit(Customer.FieldNo(Address));
                    'addressLine2':
                        exit(Customer.FieldNo("Address 2"));
                    'country':
                        exit(Customer.FieldNo("Country/Region Code"));
                    'postalCode':
                        exit(Customer.FieldNo("Post Code"));
                    'city':
                        exit(Customer.FieldNo(City));
                    'state':
                        exit(Customer.FieldNo(County));
                    'phoneNumber':
                        exit(Customer.FieldNo("Phone No."));
                    'email':
                        exit(Customer.FieldNo("E-Mail"));
                    'website':
                        exit(Customer.FieldNo("Home Page"));
                    'taxRegistrationNumber':
                        exit(Customer.FieldNo("VAT Registration No."));
                    'currencyCode':
                        exit(Customer.FieldNo("Currency Code"));
                    'salespersonCode':
                        exit(Customer.FieldNo("Salesperson Code"));
                    'blocked':
                        exit(Customer.FieldNo(Blocked));
                end;
            '/contacts':
                case Name of
                    'number':
                        exit(Contact.FieldNo("No."));
                    'type':
                        exit(Contact.FieldNo(Type));
                    'displayName':
                        exit(Contact.FieldNo(Name));
                    'jobTitle':
                        exit(Contact.FieldNo("Job Title"));
                    'companyName':
                        exit(Contact.FieldNo("Company Name"));
                    'phoneNumber':
                        exit(Contact.FieldNo("Phone No."));
                    'mobilePhoneNumber':
                        exit(Contact.FieldNo("Mobile Phone No."));
                    'email':
                        exit(Contact.FieldNo("E-Mail"));
                end;
            '/items':
                case Name of
                    'number':
                        exit(Item.FieldNo("No."));
                    'displayName':
                        exit(Item.FieldNo(Description));
                    'type':
                        exit(Item.FieldNo(Type));
                    'itemCategoryCode':
                        exit(Item.FieldNo("Item Category Code"));
                    'blocked':
                        exit(Item.FieldNo(Blocked));
                    'gtin':
                        exit(Item.FieldNo(GTIN));
                    'baseUnitOfMeasureCode':
                        exit(Item.FieldNo("Base Unit of Measure"));
                    'unitPrice':
                        exit(Item.FieldNo("Unit Price"));
                    'unitCost':
                        exit(Item.FieldNo("Unit Cost"));
                    'generalProductPostingGroupCode':
                        exit(Item.FieldNo("Gen. Prod. Posting Group"));
                    'inventoryPostingGroupCode':
                        exit(Item.FieldNo("Inventory Posting Group"));
                    'taxGroupCode':
                        exit(Item.FieldNo("Tax Group Code"));
                end;
        end;
        exit(0);
    end;

    // Validate, not assign: Business Central's own checks and the fields they fill in are what an
    // edit through the API runs too.
    local procedure SetField(var RecRef: RecordRef; Path: Text; Name: Text; Body: JsonObject)
    var
        FldRef: FieldRef;
        Token: JsonToken;
        Value: JsonValue;
        DateValue: Date;
        OrdinalValue: Integer;
    begin
        Body.Get(Name, Token);
        if not Token.IsValue() then
            Error(BadBodyValueErr, Name, Path);
        Value := Token.AsValue();
        FldRef := RecRef.Field(FieldOf(Path, Name));
        case FldRef.Type of
            FieldType::Code, FieldType::Text:
                if Value.IsNull() then
                    FldRef.Validate('')
                else
                    FldRef.Validate(Value.AsText());
            FieldType::Decimal:
                if Value.IsNull() then
                    FldRef.Validate(0)
                else
                    FldRef.Validate(Value.AsDecimal());
            FieldType::Boolean:
                FldRef.Validate((not Value.IsNull()) and Value.AsBoolean());
            FieldType::Date:
                begin
                    if not Value.IsNull() then
                        if not Evaluate(DateValue, Value.AsText(), 9) then
                            Error(BadBodyValueErr, Name, Path);
                    FldRef.Validate(DateValue);
                end;
            FieldType::Option:
                begin
                    // An enum's name as the API writes it: Non_x002D_Inventory (GER-181).
                    OrdinalValue := Records.Ordinal(FldRef, Records.Decode(Value.AsText()));
                    if OrdinalValue < 0 then
                        Error(BadBodyValueErr, Name, Path);
                    FldRef.Validate(OrdinalValue);
                end;
            else
                Error(BadBodyValueErr, Name, Path);
        end;
    end;

    // ---------- the quote ----------

    // The CRM's approved quote, with its lines, as a Business Central sales quote. A quote commits
    // nothing - no stock reserved, nothing posted - which is why it is what the CRM sends (0017 D11).
    // The price is the one the customer was shown; the VAT is Business Central's to work out (D17).
    local procedure CreateQuote(Body: JsonObject; var Status: Integer): JsonObject
    var
        SalesHeader: Record "Sales Header";
        Customer: Record Customer;
        Token: JsonToken;
        LineToken: JsonToken;
        Name: Text;
        LineNo: Integer;
    begin
        foreach Name in Body.Keys() do
            if not QuoteFields().Contains(Name) then
                Error(UnknownBodyFieldErr, Name, '/salesQuotes');
        if not FindCustomer(Body, Customer) then
            Error(NoCustomerErr, Records.TextOf(Body, 'customerNumber'));

        SalesHeader.Init();
        SalesHeader.Validate("Document Type", SalesHeader."Document Type"::Quote);
        SalesHeader.Insert(true);
        SalesHeader.Validate("Sell-to Customer No.", Customer."No.");
        if Records.TextOf(Body, 'documentDate') <> '' then
            SalesHeader.Validate("Document Date", DateOf(Body, 'documentDate'));
        if Records.TextOf(Body, 'validUntilDate') <> '' then
            SalesHeader.Validate("Quote Valid Until Date", DateOf(Body, 'validUntilDate'));
        // The CRM's number: how a quote whose answer was lost is found again instead of being
        // sent twice (0017 D16).
        if Body.Contains('externalDocumentNumber') then
            SalesHeader.Validate("External Document No.", Records.TextOf(Body, 'externalDocumentNumber'));
        if Body.Contains('currencyCode') then
            SalesHeader.Validate("Currency Code", DocumentCurrency(Records.TextOf(Body, 'currencyCode')));
        SalesHeader.Modify(true);

        if Body.Get('salesQuoteLines', Token) then begin
            if not Token.IsArray() then
                Error(BadBodyValueErr, 'salesQuoteLines', '/salesQuotes');
            foreach LineToken in Token.AsArray() do begin
                if not LineToken.IsObject() then
                    Error(BadBodyValueErr, 'salesQuoteLines', '/salesQuotes');
                LineNo += 10000;
                AddLine(SalesHeader, LineNo, LineToken.AsObject());
            end;
        end;

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        Status := 0;
        exit(Records.DocumentJson(SalesHeader, '/salesQuotes', 'salesQuoteLines', true));
    end;

    local procedure AddLine(SalesHeader: Record "Sales Header"; LineNo: Integer; Line: JsonObject)
    var
        SalesLine: Record "Sales Line";
        Name: Text;
        LineType: Text;
    begin
        foreach Name in Line.Keys() do
            if not LineFields().Contains(Name) then
                Error(UnknownBodyFieldErr, Name, 'salesQuoteLines');

        SalesLine.Init();
        SalesLine.Validate("Document Type", SalesHeader."Document Type");
        SalesLine.Validate("Document No.", SalesHeader."No.");
        SalesLine."Line No." := LineNo;
        // A line names its item by number. Without a type it is an item line, as every line the
        // CRM sends is; a comment line carries a description and nothing else.
        LineType := Records.Decode(Records.TextOf(Line, 'lineType'));
        case LineType of
            '', 'Item':
                SalesLine.Validate(Type, SalesLine.Type::Item);
            'Comment':
                SalesLine.Validate(Type, SalesLine.Type::" ");
            else
                Error(BadBodyValueErr, 'lineType', 'salesQuoteLines');
        end;
        if Records.TextOf(Line, 'lineObjectNumber') <> '' then
            SalesLine.Validate("No.", Records.TextOf(Line, 'lineObjectNumber'));
        // After the number, which fills the description in from the item.
        if Line.Contains('description') then
            SalesLine.Validate(Description, CopyStr(Records.TextOf(Line, 'description'), 1, MaxStrLen(SalesLine.Description)));
        if Records.TextOf(Line, 'unitOfMeasureCode') <> '' then
            SalesLine.Validate("Unit of Measure Code", Records.TextOf(Line, 'unitOfMeasureCode'));
        if Line.Contains('quantity') then
            SalesLine.Validate(Quantity, DecimalOf(Line, 'quantity'));
        // After the quantity, which looks the price up again from their price lists.
        if Line.Contains('unitPrice') then
            SalesLine.Validate("Unit Price", DecimalOf(Line, 'unitPrice'));
        if Line.Contains('discountPercent') then
            SalesLine.Validate("Line Discount %", DecimalOf(Line, 'discountPercent'));
        SalesLine.Insert(true);
    end;

    local procedure FindCustomer(Body: JsonObject; var Customer: Record Customer): Boolean
    var
        Id: Guid;
    begin
        if Records.TextOf(Body, 'customerNumber') <> '' then
            exit(Customer.Get(Records.TextOf(Body, 'customerNumber')));
        if Evaluate(Id, Records.TextOf(Body, 'customerId')) then
            exit(Customer.GetBySystemId(Id));
        exit(false);
    end;

    // The CRM names the quote's currency always; Business Central's own is a blank code.
    local procedure DocumentCurrency(CurrencyCode: Text): Code[10]
    var
        GLSetup: Record "General Ledger Setup";
    begin
        CurrencyCode := UpperCase(DelChr(CurrencyCode, '<>', ' '));
        if GLSetup.Get() then
            if CurrencyCode = GLSetup."LCY Code" then
                exit('');
        exit(CopyStr(CurrencyCode, 1, 10));
    end;

    local procedure QuoteFields() Names: List of [Text]
    begin
        Names.Add('customerNumber');
        Names.Add('customerId');
        Names.Add('externalDocumentNumber');
        Names.Add('documentDate');
        Names.Add('validUntilDate');
        Names.Add('currencyCode');
        Names.Add('salesQuoteLines');
    end;

    local procedure LineFields() Names: List of [Text]
    begin
        Names.Add('lineType');
        Names.Add('lineObjectNumber');
        Names.Add('description');
        Names.Add('unitOfMeasureCode');
        Names.Add('quantity');
        Names.Add('unitPrice');
        Names.Add('discountPercent');
    end;

    local procedure DateOf(Json: JsonObject; Name: Text): Date
    var
        Value: Date;
    begin
        if not Evaluate(Value, Records.TextOf(Json, Name), 9) then
            Error(BadBodyValueErr, Name, '/salesQuotes');
        exit(Value);
    end;

    local procedure DecimalOf(Json: JsonObject; Name: Text): Decimal
    var
        Token: JsonToken;
    begin
        Json.Get(Name, Token);
        if not Token.IsValue() then
            Error(BadBodyValueErr, Name, 'salesQuoteLines');
        if Token.AsValue().IsNull() then
            exit(0);
        exit(Token.AsValue().AsDecimal());
    end;

    var
        Records: Codeunit "Magic CRM Records";
        NotWritableErr: Label 'The extension does not %1 %2.', Comment = '%1 is the method, %2 the API path.';
        NotFoundErr: Label '%1 is not there.', Comment = '%1 is the API path with its id.';
        ChangedErr: Label '%1 has changed since Magic CRM last read it.', Comment = '%1 is the API path with its id.';
        UnknownBodyFieldErr: Label '%1 is not a field the extension writes in %2.', Comment = '%1 is the field, %2 the API path.';
        BadBodyValueErr: Label 'The value of %1 in %2 cannot be written.', Comment = '%1 is the field, %2 the API path.';
        NoCustomerErr: Label 'There is no customer %1 for the quote.', Comment = '%1 is the customer number.';
}
