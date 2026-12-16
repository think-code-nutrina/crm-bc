// The sign-in window of Connect (PRD 0037 D2). Business Central's own OAuthControlAddIn opens Magic
// CRM's consent screen in a window, and its landing page (OAuthLanding.htm) hands back what the
// consent screen sent there: "code=...&state=..." or an error. The Shopify connector does exactly
// this (ShpfyAuthentication.Page.al in microsoft/BCApps). Rejected: a control add-in of our own,
// JavaScript to maintain for what the platform already does.
page 80131 "Magic CRM Connect"
{
    Caption = 'Waiting for Magic CRM - do not close this page';
    PageType = NavigatePage;
    Editable = false;
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    LinksAllowed = false;
    UsageCategory = None;
    Extensible = false;

    layout
    {
        area(Content)
        {
            usercontrol(OAuthIntegration; OAuthControlAddIn)
            {
                ApplicationArea = All;

                trigger AuthorizationCodeRetrieved(Code: Text)
                begin
                    Answer := Code;
                    CurrPage.Close();
                end;

                trigger AuthorizationErrorOccurred(Error: Text; Desc: Text)
                begin
                    Failure := StrSubstNo(FailureLbl, Error, Desc);
                    CurrPage.Close();
                end;

                trigger ControlAddInReady()
                begin
                    CurrPage.OAuthIntegration.StartAuthorization(AuthorizeUrl);
                end;
            }
        }
    }

    procedure SetAuthorizeUrl(Url: Text)
    begin
        AuthorizeUrl := Url;
    end;

    // The landing page's query string, without the leading '?': code=...&state=...
    procedure GetAnswer(): Text
    begin
        exit(Answer);
    end;

    procedure GetFailure(): Text
    begin
        exit(Failure);
    end;

    var
        AuthorizeUrl: Text;
        Answer: Text;
        Failure: Text;
        FailureLbl: Label 'Magic CRM did not connect: %1 %2', Comment = '%1 is the error code, %2 its description.';
}
