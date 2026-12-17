// salesOrders (entity 5): orders, of the salespeople Magic CRM Scope Setup allows, with their lines
// under salesOrderLines. status is the API v2.0 word (an open document is Draft), as push sends it.
// Cursor: systemRowVersion of the header, bounded; a changed line is found through salesOrderLines.
page 80138 "Magic CRM API Sales Orders"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'salesOrder';
    EntitySetName = 'salesOrders';
    SourceTable = "Sales Header";
    ODataKeyFields = SystemId;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    DataAccessIntent = ReadOnly;
    Extensible = false;

    layout
    {
        area(Content)
        {
            repeater(Records)
            {
                field(id; Rec.SystemId)
                {
                }
                field(number; Rec."No.")
                {
                }
                field(externalDocumentNumber; Rec."External Document No.")
                {
                }
                field(customerId; CustomerId)
                {
                }
                field(customerNumber; Rec."Sell-to Customer No.")
                {
                }
                field(customerName; Rec."Sell-to Customer Name")
                {
                }
                field(orderDate; Rec."Order Date")
                {
                }
                field(salespersonCode; Rec."Salesperson Code")
                {
                }
                field(currencyCode; Rec."Currency Code")
                {
                }
                field(status; Status)
                {
                }
                field(totalAmountExcludingTax; Rec.Amount)
                {
                }
                field(totalTaxAmount; TaxAmount)
                {
                }
                field(totalAmountIncludingTax; Rec."Amount Including VAT")
                {
                }
                field(systemRowVersion; Rec.SystemRowVersion)
                {
                }
                field(lastModifiedDateTime; Rec.SystemModifiedAt)
                {
                }
                part(salesOrderLines; "Magic CRM API Order Lines")
                {
                    EntityName = 'salesOrderLine';
                    EntitySetName = 'salesOrderLines';
                    SubPageLink = "Document Type" = field("Document Type"), "Document No." = field("No.");
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.ReadIsolation := IsolationLevel::ReadCommitted;
        Rec.FilterGroup(2);
        Rec.SetFilter(SystemRowVersion, Scope.BoundFilter());
        Rec.SetRange("Document Type", Rec."Document Type"::Order);
        Scope.ApplyOrderScope(Rec);
        Rec.FilterGroup(0);
    end;

    trigger OnAfterGetRecord()
    var
        Customer: Record Customer;
    begin
        Rec.CalcFields(Amount, "Amount Including VAT");
        TaxAmount := Rec."Amount Including VAT" - Rec.Amount;
        Clear(CustomerId);
        if Customer.Get(Rec."Sell-to Customer No.") then
            CustomerId := Customer.SystemId;
        Status := Records.DocumentStatus(Rec);
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
        Records: Codeunit "Magic CRM Records";
        CustomerId: Guid;
        TaxAmount: Decimal;
        Status: Text;
}
