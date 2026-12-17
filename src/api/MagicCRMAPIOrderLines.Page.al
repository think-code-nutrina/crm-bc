// salesOrderLines: an order's lines, under salesOrders and on their own. On their own they find the
// orders whose lines changed (an edited line does not touch its header): documentId and the cursor,
// systemRowVersion, bounded. One page serves both, as Business Central publishes one entity set per
// name; the PRD's top-level set of two fields is this page read with $select.
page 80139 "Magic CRM API Order Lines"
{
    PageType = API;
    APIPublisher = 'magicCrm';
    APIGroup = 'sync';
    APIVersion = 'v1.0';
    EntityName = 'salesOrderLine';
    EntitySetName = 'salesOrderLines';
    SourceTable = "Sales Line";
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
                field(documentId; DocumentId)
                {
                }
                field(sequence; Rec."Line No.")
                {
                }
                field(lineObjectNumber; Rec."No.")
                {
                }
                field(description; Rec.Description)
                {
                }
                field(unitOfMeasureCode; Rec."Unit of Measure Code")
                {
                }
                field(quantity; Rec.Quantity)
                {
                }
                field(unitPrice; Rec."Unit Price")
                {
                }
                field(discountPercent; Rec."Line Discount %")
                {
                }
                field(netAmount; Rec.Amount)
                {
                }
                field(systemRowVersion; Rec.SystemRowVersion)
                {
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
        Rec.FilterGroup(0);
    end;

    trigger OnAfterGetRecord()
    var
        SalesHeader: Record "Sales Header";
    begin
        Clear(DocumentId);
        if SalesHeader.Get(Rec."Document Type", Rec."Document No.") then
            DocumentId := SalesHeader.SystemId;
    end;

    var
        Scope: Codeunit "Magic CRM Scope";
        DocumentId: Guid;
}
