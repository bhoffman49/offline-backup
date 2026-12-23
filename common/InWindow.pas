unit InWindow;

{ Shows a dialog as a page inside the main window, under the ribbon, instead of as a pop-up. It behaves like ShowModal:
  the call returns when the page is answered, and the ribbon is locked until then. }

{$IFDEF FPC}{$mode delphi}{$H+}{$ENDIF}

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls;

// Near: the main form, or any control or frame in it. Fill: the page takes all the room, otherwise it keeps its size
function ShowInWindow(Dialog: TForm; Near: TComponent; Fill: Boolean; Focus: TWinControl): Integer;

implementation

uses
  Ribbon;

type
  { Stands in for the buttons' ModalResult: once the dialog has a parent, a button would give its result to the
    main window instead of to the dialog }
  TAnswer = class(TComponent)
  public
    Dialog: TForm;
    procedure Click(Sender: TObject);
    {$IFDEF FPC}
    procedure KeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    {$ENDIF}
  end;

procedure TAnswer.Click(Sender: TObject);
begin
  Dialog.ModalResult := (Sender as TButton).Tag;
end;

{$IFDEF FPC}
{ The VCL hands Esc and Enter on to a form inside a form; the LCL only looks at the main window's own buttons }
procedure TAnswer.KeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  I: Integer;
  B: TButton;
begin
  if (Shift <> []) or not (Key in [VK_ESCAPE, VK_RETURN]) then Exit;
  if (Screen.ActiveCustomForm <> nil) and (Screen.ActiveCustomForm <> Dialog) and
    (Screen.ActiveCustomForm <> GetParentForm(Dialog)) then Exit;        // a question box is open on top
  if (Key = VK_RETURN) and (Screen.ActiveControl is TButton) then Exit;  // that button's own
  for I := 0 to Dialog.ComponentCount - 1 do
    if Dialog.Components[I] is TButton then
    begin
      B := TButton(Dialog.Components[I]);
      if ((Key = VK_ESCAPE) and B.Cancel) or ((Key = VK_RETURN) and B.Default) then
      begin
        Key := 0;
        if B.Enabled then B.Click;
        Exit;
      end;
    end;
end;
{$ENDIF}

function MainOf(Near: TComponent): TCustomForm;
begin
  Result := nil;
  if Near is TCustomForm then Result := TCustomForm(Near)
  else if Near is TControl then Result := GetParentForm(TControl(Near));
  if Result = nil then Result := Application.MainForm;
end;

function ShowInWindow(Dialog: TForm; Near: TComponent; Fill: Boolean; Focus: TWinControl): Integer;
var
  Main: TCustomForm;
  Bar: TRibbon;
  Page, Title: TPanel;
  TitleText: TLabel;
  Answer: TAnswer;
  Hidden: TList;
  I, OldW, OldH: Integer;
  B: TButton;
begin
  Main := MainOf(Near);
  Bar := nil;
  for I := 0 to Main.ControlCount - 1 do
    if Main.Controls[I] is TRibbon then Bar := TRibbon(Main.Controls[I]);
  Hidden := TList.Create;
  Page := TPanel.Create(nil);
  Answer := TAnswer.Create(nil);
  try
    Answer.Dialog := Dialog;
    for I := 0 to Dialog.ComponentCount - 1 do
      if Dialog.Components[I] is TButton then
      begin
        B := TButton(Dialog.Components[I]);
        if (B.ModalResult = 0) or Assigned(B.OnClick) then Continue;
        B.Tag := B.ModalResult;
        B.ModalResult := 0;
        B.OnClick := Answer.Click;
      end;
    // the area shown now goes away while the page is open
    for I := 0 to Main.ControlCount - 1 do
      if (Main.Controls[I].Align = alClient) and Main.Controls[I].Visible then Hidden.Add(Main.Controls[I]);
    if Bar <> nil then Bar.Locked := True;
    Page.Visible := False;
    Page.Parent := Main;
    Page.Align := alClient;
    Page.BevelOuter := bvNone;
    Page.Caption := '';
    Title := TPanel.Create(Page);
    Title.Parent := Page;
    Title.Align := alTop;
    Title.BevelOuter := bvNone;
    Title.Height := MulDiv(40, Main.PixelsPerInch, 96);
    {$IFNDEF FPC}
    Title.ParentBackground := False;
    {$ENDIF}
    Title.Color := RIBBON_STRIP;
    TitleText := TLabel.Create(Page);
    TitleText.Parent := Title;
    TitleText.Font.Size := 11;
    TitleText.Font.Style := [fsBold];
    TitleText.Caption := Dialog.Caption;
    TitleText.Left := MulDiv(12, Main.PixelsPerInch, 96);
    TitleText.Top := MulDiv(9, Main.PixelsPerInch, 96);
    OldW := Dialog.ClientWidth;
    OldH := Dialog.ClientHeight;
    Dialog.Constraints.MinWidth := 0;
    Dialog.Constraints.MinHeight := 0;
    Dialog.Position := poDesigned;
    Dialog.BorderStyle := bsNone;
    Dialog.Color := clWindow;
    {$IFNDEF FPC}
    Page.ParentBackground := False;
    {$ENDIF}
    Page.Color := clWindow;
    Dialog.Parent := Page;
    if Fill then Dialog.Align := alClient
    else Dialog.SetBounds(0, Title.Height, OldW, OldH);
    for I := 0 to Hidden.Count - 1 do TControl(Hidden[I]).Visible := False;
    Page.Visible := True;
    Dialog.Visible := True;
    if (Focus <> nil) and Focus.CanFocus and Main.Visible then Focus.SetFocus;
    {$IFDEF FPC}
    Application.AddOnKeyDownBeforeHandler(Answer.KeyDown);
    {$ENDIF}
    Dialog.ModalResult := 0;
    repeat
      Application.HandleMessage;
      if Application.Terminated then Dialog.ModalResult := mrCancel;
    until Dialog.ModalResult <> 0;
    Result := Dialog.ModalResult;
  finally
    {$IFDEF FPC}
    Application.RemoveOnKeyDownBeforeHandler(Answer.KeyDown);
    {$ENDIF}
    Dialog.Visible := False;
    Dialog.Parent := nil;
    Page.Visible := False;
    for I := 0 to Hidden.Count - 1 do TControl(Hidden[I]).Visible := True;
    if Bar <> nil then Bar.Locked := False;
    Page.Free;
    Hidden.Free;
    Answer.Free;
  end;
end;

end.
