// The writes Magic CRM asks for: customers and contacts created and updated, items and quotes
// created (PRD 0036). Nothing is deleted.
//
// Magic CRM decides what is pending - a record of ours that differs from what both sides last agreed,
// a company offered to the ERP, a SKU added to the price list, an approved quote - and hands each one
// over with the fields to write. This codeunit knows the tables: which Business Central field each
// API name is, and the order a person would fill the card in, so Business Central's own triggers run
// as they would for that person (country before post code, post code before city).
//
// One write at a time, inside `if Task.Run()` (codeunit Magic CRM Task): an error here is Business
// Central refusing the write, the transaction is rolled back, and the outcome is `refused` with its
// words. The outcomes that are not refusals - `changed`, `gone` - write nothing and end normally.
codeunit 80114 "Magic CRM Writes"
{
    Access = Internal;

    // Outcome is written, changed or gone; Answer is the record as Business Central holds it now
    // (written, changed). A refusal is an error.
    procedure Write(Work: JsonObject; var Outcome: Text; var Answer: JsonObject)
    var
        Entity: Text;
        Operation: Text;
    begin
        Entity := Records.TextOf(Work, 'entity');
        Operation := Records.TextOf(Work, 'operation');
        if (Operation = 'update') and ((Entity = 'customer') or (Entity = 'contact')) then
            Update(Entity, Work, Outcome, Answer)
        else
            if (Operation = 'create') and (Entity = 'quote') then
                CreateQuote(Work, Outcome, Answer)
            else
                if (Operation = 'create') and ((Entity = 'customer') or (Entity = 'contact') or (Entity = 'item')) then
                    Create(Entity, Work, Outcome, Answer)
                else
                    Error(NotWritableErr, Operation, Entity);
    end;

    // ---------- an update ----------

    // Only if the record is still the version Magic CRM last saw (PRD 0036, How a run works, step 2):
    // the record is locked, its W/"<SystemRowVersion>" compared with if_match, and nothing is written
    // when they differ. The record goes back as it is, and Magic CRM merges it - their change comes
    // in, or the link becomes a conflict. Rejected: comparing SystemModifiedAt, which two writes in
    // one tick can share; and reading before writing, which leaves the same gap between the two.
    local procedure Update(Entity: Text; Work: JsonObject; var Outcome: Text; var Answer: JsonObject)
    var
        RecRef: RecordRef;
        Body: JsonObject;
        Id: Guid;
        IfMatch: Text;
    begin
        Body := Records.ObjectOf(Work, 'body');
        RefuseUnknown(Entity, Body);
        if not Evaluate(Id, Records.TextOf(Work, 'id')) then begin
            Outcome := 'gone';
            exit;
        end;
        RecRef.Open(TableOf(Entity));
        // UPDLOCK on what is read next, until the transaction ends: nobody changes the record
        // between the comparison and the write.
        RecRef.LockTable();
        if not RecRef.GetBySystemId(Id) then begin
            Outcome := 'gone';
            exit;
        end;
        IfMatch := Records.TextOf(Work, 'if_match');
        if (IfMatch <> '') and (IfMatch <> '*') and (IfMatch <> Records.TextOf(RecordJsonOf(RecRef), '@odata.etag')) then begin
            Outcome := 'changed';
            Answer := RecordJsonOf(RecRef);
            exit;
        end;
        ApplyBody(RecRef, Entity, Body);
        RecRef.Modify(true);
        RecRef.Get(RecRef.RecordId());
        Outcome := 'written';
        Answer := RecordJsonOf(RecRef);
    end;

    // ---------- a create ----------

    // The record is made under Magic CRM's request id, `create_id`, as its SystemId, and looked for
    // by it first: a create whose answer was lost is sent again and finds the record it made, with no
    // state kept here and whatever the record has or lacks (PRD 0036 D6, CRM-523). The SystemId's
    // unique index also stops two runs from both making it. Only an item is still looked for by its
    // number too - a number is its key, and one made by hand is the same item. A customer or a person
    // is not looked for by tax ID or email any more: a match is a question for a person, which Magic
    // CRM asks before it sends the create, and "create a second one anyway" must make a second one.
    // Without `create_id` (a Magic CRM from before it), `lookup` alone, as before.
    // Rejected: a CRM-id field on Customer and Contact, or a mapping table, which would be state in
    // Business Central that erp_links already holds.
    local procedure Create(Entity: Text; Work: JsonObject; var Outcome: Text; var Answer: JsonObject)
    var
        RecRef: RecordRef;
        Contact: Record Contact;
        Body: JsonObject;
        CompanyNo: Code[20];
        CreateId: Guid;
        HasCreateId: Boolean;
    begin
        Body := Records.ObjectOf(Work, 'body');
        RefuseUnknown(Entity, Body);
        HasCreateId := Evaluate(CreateId, Records.TextOf(Work, 'create_id'));
        if HasCreateId then begin
            RecRef.Open(TableOf(Entity));
            if RecRef.GetBySystemId(CreateId) then begin
                Outcome := 'written';
                Answer := RecordJsonOf(RecRef);
                exit;
            end;
            RecRef.Close();
        end;
        if Entity = 'contact' then
            CompanyNo := CompanyOf(Work);
        if (Entity = 'item') or not HasCreateId then
            if Found(Entity, Records.ObjectOf(Work, 'lookup'), CompanyNo, RecRef) then begin
                Outcome := 'written';
                Answer := RecordJsonOf(RecRef);
                exit;
            end;

        RecRef.Open(TableOf(Entity));
        RecRef.Init();
        if HasCreateId then
            RecRef.Field(RecRef.SystemIdNo()).Value(CreateId);
        // The number first: blank, Insert(true) takes the next from the number series, as the API
        // does. Given, Business Central checks the series allows it.
        if Body.Contains('number') then
            SetField(RecRef, Entity, 'number', Body);
        // With the SystemId given: the insert keeps it instead of making one. OnInsert runs either
        // way, so the number series, the templates and a customer's company contact are as before.
        RecRef.Insert(true, HasCreateId);

        // A person under its customer's company contact, before anything else: validating the
        // company fills the address in, and the person's own fields then go on top (PRD 0036 D7).
        // Rejected: companyName alone, which two firms of one name break (CRM-247).
        if Entity = 'contact' then begin
            RecRef.SetTable(Contact);
            Contact.Validate(Type, Contact.Type::Person);
            Contact.Validate("Company No.", CompanyNo);
            Contact.Modify(true);
            RecRef.Get(Contact.RecordId());
        end;

        ApplyBody(RecRef, Entity, Body);
        RecRef.Modify(true);
        RecRef.Get(RecRef.RecordId());
        Outcome := 'written';
        Answer := RecordJsonOf(RecRef);
    end;

    // The company contact a new person goes under: the one Magic CRM knows, or the customer's,
    // through Contact Business Relation.
    local procedure CompanyOf(Work: JsonObject): Code[20]
    var
        Contact: Record Contact;
        CompanyNo: Text;
    begin
        CompanyNo := Records.TextOf(Work, 'company_number');
        if CompanyNo <> '' then
            if Contact.Get(CopyStr(CompanyNo, 1, MaxStrLen(Contact."No."))) then
                if Contact.Type = Contact.Type::Company then
                    exit(Contact."No.");
        CompanyNo := Records.CompanyContactOf(CopyStr(Records.TextOf(Work, 'customer_number'), 1, 20));
        if CompanyNo = '' then
            Error(NoCompanyContactErr, Records.TextOf(Work, 'customer_number'));
        exit(CopyStr(CompanyNo, 1, 20));
    end;

    local procedure Found(Entity: Text; Lookup: JsonObject; CompanyNo: Code[20]; var RecRef: RecordRef): Boolean
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Item: Record Item;
        LookupField: Text;
        Value: Text;
    begin
        LookupField := Records.TextOf(Lookup, 'field');
        Value := Records.TextOf(Lookup, 'value');
        if (LookupField = '') or (Value = '') then
            exit(false);
        case Entity + '.' + LookupField of
            'customer.taxRegistrationNumber':
                begin
                    Customer.SetRange("VAT Registration No.", CopyStr(Value, 1, MaxStrLen(Customer."VAT Registration No.")));
                    if not Customer.FindFirst() then
                        exit(false);
                    RecRef.GetTable(Customer);
                end;
            'contact.email':
                begin
                    // Among the customer's people only: the same address at another firm is another person.
                    Contact.SetRange("Company No.", CompanyNo);
                    Contact.SetRange(Type, Contact.Type::Person);
                    Contact.SetRange("E-Mail", CopyStr(Value, 1, MaxStrLen(Contact."E-Mail")));
                    if not Contact.FindFirst() then
                        exit(false);
                    RecRef.GetTable(Contact);
                end;
            'item.number':
                begin
                    if not Item.Get(CopyStr(Value, 1, MaxStrLen(Item."No."))) then
                        exit(false);
                    RecRef.GetTable(Item);
                end;
            else
                Error(UnknownLookupErr, LookupField, Entity);
        end;
        exit(true);
    end;

    // ---------- fields ----------

    local procedure TableOf(Entity: Text): Integer
    begin
        case Entity of
            'customer':
                exit(Database::Customer);
            'contact':
                exit(Database::Contact);
            'item':
                exit(Database::Item);
        end;
        Error(NotWritableErr, 'write', Entity);
    end;

    local procedure RecordJsonOf(var RecRef: RecordRef): JsonObject
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Item: Record Item;
    begin
        case RecRef.Number of
            Database::Customer:
                begin
                    RecRef.SetTable(Customer);
                    exit(Records.CustomerJson(Customer, false));
                end;
            Database::Contact:
                begin
                    RecRef.SetTable(Contact);
                    exit(Records.ContactJson(Contact));
                end;
            Database::Item:
                begin
                    RecRef.SetTable(Item);
                    exit(Records.ItemJson(Item));
                end;
        end;
    end;

    // Every field of the body but the number, in the order of WriteOrder. A contact's type is set
    // before its company, in Create.
    local procedure ApplyBody(var RecRef: RecordRef; Entity: Text; Body: JsonObject)
    var
        Name: Text;
    begin
        foreach Name in WriteOrder(Entity) do
            if (Name <> 'number') and not ((Entity = 'contact') and (Name = 'type')) and Body.Contains(Name) then
                SetField(RecRef, Entity, Name, Body);
    end;

    // A body field the extension does not know is refused, as the API refuses one; it is never
    // dropped quietly.
    local procedure RefuseUnknown(Entity: Text; Body: JsonObject)
    var
        Name: Text;
    begin
        foreach Name in Body.Keys() do
            if not WriteOrder(Entity).Contains(Name) then
                Error(UnknownBodyFieldErr, Name, Entity);
    end;

    // The fields a body may set, and the order they are validated in: the order a person fills
    // the card in. Country before post code and post code before city, because validating a post
    // code fills the city in.
    local procedure WriteOrder(Entity: Text) Names: List of [Text]
    begin
        case Entity of
            'customer':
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
            'contact':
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
            'item':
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

    local procedure FieldOf(Entity: Text; Name: Text): Integer
    var
        Customer: Record Customer;
        Contact: Record Contact;
        Item: Record Item;
    begin
        case Entity of
            'customer':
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
            'contact':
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
            'item':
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
    // edit by a person runs too.
    local procedure SetField(var RecRef: RecordRef; Entity: Text; Name: Text; Body: JsonObject)
    var
        FldRef: FieldRef;
        Token: JsonToken;
        Value: JsonValue;
        DateValue: Date;
        OrdinalValue: Integer;
    begin
        Body.Get(Name, Token);
        if not Token.IsValue() then
            Error(BadBodyValueErr, Name, Entity);
        Value := Token.AsValue();
        FldRef := RecRef.Field(FieldOf(Entity, Name));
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
                            Error(BadBodyValueErr, Name, Entity);
                    FldRef.Validate(DateValue);
                end;
            FieldType::Option:
                begin
                    // An enum's name as the API writes it: Non_x002D_Inventory (GER-181).
                    OrdinalValue := Records.Ordinal(FldRef, Records.Decode(Value.AsText()));
                    if OrdinalValue < 0 then
                        Error(BadBodyValueErr, Name, Entity);
                    FldRef.Validate(OrdinalValue);
                end;
            else
                Error(BadBodyValueErr, Name, Entity);
        end;
    end;

    // ---------- the quote ----------

    // The CRM's approved quote, with its lines, as a Business Central sales quote. A quote commits
    // nothing - no stock reserved, nothing posted - which is why it is what the CRM sends (0017 D11).
    // The price is the one the customer was shown; the VAT is Business Central's to work out (D17).
    // Made under Magic CRM's request id (`create_id`) as its SystemId and looked for by it first, then
    // by External Document No., the CRM's number: a quote whose answer was lost is found again instead
    // of being made twice (0017 D16, PRD 0036 D6, CRM-523).
    local procedure CreateQuote(Work: JsonObject; var Outcome: Text; var Answer: JsonObject)
    var
        SalesHeader: Record "Sales Header";
        Customer: Record Customer;
        Body: JsonObject;
        Lookup: JsonObject;
        Token: JsonToken;
        LineToken: JsonToken;
        Name: Text;
        LineNo: Integer;
        CreateId: Guid;
        HasCreateId: Boolean;
    begin
        Body := Records.ObjectOf(Work, 'body');
        HasCreateId := Evaluate(CreateId, Records.TextOf(Work, 'create_id'));
        if HasCreateId then
            if SalesHeader.GetBySystemId(CreateId) then begin
                Outcome := 'written';
                Answer := Records.DocumentJson(SalesHeader, true);
                exit;
            end;
        Lookup := Records.ObjectOf(Work, 'lookup');
        if (Records.TextOf(Lookup, 'field') = 'externalDocumentNumber') and (Records.TextOf(Lookup, 'value') <> '') then begin
            SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Quote);
            SalesHeader.SetRange("External Document No.", CopyStr(Records.TextOf(Lookup, 'value'), 1, MaxStrLen(SalesHeader."External Document No.")));
            if SalesHeader.FindFirst() then begin
                Outcome := 'written';
                Answer := Records.DocumentJson(SalesHeader, true);
                exit;
            end;
        end;

        foreach Name in Body.Keys() do
            if not QuoteFields().Contains(Name) then
                Error(UnknownBodyFieldErr, Name, 'quote');
        if not FindCustomer(Body, Customer) then
            Error(NoCustomerErr, Records.TextOf(Body, 'customerNumber'));

        SalesHeader.Reset();
        SalesHeader.Init();
        SalesHeader.Validate("Document Type", SalesHeader."Document Type"::Quote);
        if HasCreateId then
            SalesHeader.SystemId := CreateId;
        SalesHeader.Insert(true, HasCreateId);
        SalesHeader.Validate("Sell-to Customer No.", Customer."No.");
        if Records.TextOf(Body, 'documentDate') <> '' then
            SalesHeader.Validate("Document Date", DateOf(Body, 'documentDate'));
        if Records.TextOf(Body, 'validUntilDate') <> '' then
            SalesHeader.Validate("Quote Valid Until Date", DateOf(Body, 'validUntilDate'));
        if Body.Contains('externalDocumentNumber') then
            SalesHeader.Validate("External Document No.", CopyStr(Records.TextOf(Body, 'externalDocumentNumber'), 1, MaxStrLen(SalesHeader."External Document No.")));
        if Body.Contains('currencyCode') then
            SalesHeader.Validate("Currency Code", DocumentCurrency(Records.TextOf(Body, 'currencyCode')));
        SalesHeader.Modify(true);

        if Body.Get('salesQuoteLines', Token) then begin
            if not Token.IsArray() then
                Error(BadBodyValueErr, 'salesQuoteLines', 'quote');
            foreach LineToken in Token.AsArray() do begin
                if not LineToken.IsObject() then
                    Error(BadBodyValueErr, 'salesQuoteLines', 'quote');
                LineNo += 10000;
                AddLine(SalesHeader, LineNo, LineToken.AsObject());
            end;
        end;

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        Outcome := 'written';
        Answer := Records.DocumentJson(SalesHeader, true);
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
            SalesLine.Validate("No.", CopyStr(Records.TextOf(Line, 'lineObjectNumber'), 1, MaxStrLen(SalesLine."No.")));
        // After the number, which fills the description in from the item.
        if Line.Contains('description') then
            SalesLine.Validate(Description, CopyStr(Records.TextOf(Line, 'description'), 1, MaxStrLen(SalesLine.Description)));
        if Records.TextOf(Line, 'unitOfMeasureCode') <> '' then
            SalesLine.Validate("Unit of Measure Code", CopyStr(Records.TextOf(Line, 'unitOfMeasureCode'), 1, MaxStrLen(SalesLine."Unit of Measure Code")));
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
            exit(Customer.Get(CopyStr(Records.TextOf(Body, 'customerNumber'), 1, MaxStrLen(Customer."No."))));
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
            Error(BadBodyValueErr, Name, 'quote');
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
        NotWritableErr: Label 'The extension does not %1 a %2.', Comment = '%1 is the operation, %2 the entity.';
        UnknownBodyFieldErr: Label '%1 is not a field the extension writes in a %2.', Comment = '%1 is the field, %2 the entity.';
        BadBodyValueErr: Label 'The value of %1 in a %2 cannot be written.', Comment = '%1 is the field, %2 the entity.';
        UnknownLookupErr: Label 'The extension cannot look a %2 up by %1.', Comment = '%1 is the field, %2 the entity.';
        NoCustomerErr: Label 'There is no customer %1 for the quote.', Comment = '%1 is the customer number.';
        NoCompanyContactErr: Label 'Customer %1 has no company contact, so a person cannot be created under it. Set Bus. Rel. Code for Customers in Marketing Setup and create the customer''s contact, then retry in Magic CRM.', Comment = '%1 is the customer number.';
}
