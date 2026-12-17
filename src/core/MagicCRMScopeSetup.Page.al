// Where this company's admin decides what Magic CRM may read (PRD 0045 D5). Both builds have it.
page 80129 "Magic CRM Scope Setup"
{
    Caption = 'Magic CRM Scope';
    PageType = Card;
    SourceTable = "Magic CRM Scope Setup";
    ApplicationArea = All;
    UsageCategory = Administration;
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(Scope)
            {
                Caption = 'What Magic CRM reads';
                field("Item Filter"; ItemFilterText)
                {
                    Caption = 'Items';
                    Editable = false;
                    ToolTip = 'Which items Magic CRM reads, and whose stock it sees. Set it with Choose items. Blank: every item. Contacts are always only the people of customers.';
                }
                field("Order Salespeople"; Rec."Order Salespeople")
                {
                    ToolTip = 'Whose orders Magic CRM reads, as a filter on the salesperson code, e.g. PS01|PS02. Blank: every order.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ChooseItems)
            {
                Caption = 'Choose items';
                ToolTip = 'Set which items Magic CRM reads, with Business Central''s filter page.';
                Image = EditFilter;

                trigger OnAction()
                var
                    Item: Record Item;
                    Builder: FilterPageBuilder;
                begin
                    Builder.AddTable(Item.TableCaption(), Database::Item);
                    if Rec."Item Filter" <> '' then
                        Builder.SetView(Item.TableCaption(), Rec."Item Filter");
                    if not Builder.RunModal() then
                        exit;
                    Rec."Item Filter" := CopyStr(Builder.GetView(Item.TableCaption(), false), 1, MaxStrLen(Rec."Item Filter"));
                    Rec.Modify();
                    CurrPage.Update(false);
                end;
            }
            action(AllItems)
            {
                Caption = 'All items';
                ToolTip = 'Let Magic CRM read every item.';
                Image = ClearFilter;

                trigger OnAction()
                begin
                    Rec."Item Filter" := '';
                    Rec.Modify();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ChooseItems_Promoted; ChooseItems)
            {
            }
        }
    }

    trigger OnOpenPage()
    begin
        if not Rec.Get() then begin
            Rec.Init();
            Rec.Insert();
        end;
    end;

    trigger OnAfterGetRecord()
    var
        Item: Record Item;
    begin
        ItemFilterText := '';
        if Rec."Item Filter" = '' then
            exit;
        Item.SetView(Rec."Item Filter");
        ItemFilterText := Item.GetFilters();
    end;

    var
        ItemFilterText: Text;
}
