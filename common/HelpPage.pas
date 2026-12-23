unit HelpPage;

{ What the Help tab shows: name, version and where the program comes from; also reached from "About Offline
  Backup..." in the main window's title-bar (system) menu. And the user guide, a page of HTML inside the exe. Built
  in code here so the Delphi VCL and Lazarus LCL editions show the same. }

{$IFDEF FPC}{$mode delphi}{$H+}{$ENDIF}

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls;

const
  // the command id of the About item in the system menu (below $F000, low 4 bits clear, as Windows asks)
  SC_ABOUTBOX = $0110;

// adds a separator and "About Offline Backup..." to the window's system menu; call it each time the window handle is made
procedure AddAboutToSystemMenu(Wnd: HWND);
// opens the user guide in the web browser
procedure OpenUserGuide(Wnd: HWND);
procedure OpenWebsite(Wnd: HWND);

type
  THelpPage = class(TPanel)
  private
    FIcon: HICON;
    FIconBox: TPaintBox;
    function Scale(N: Integer): Integer;
    function TextWidthOf(L: TLabel): Integer;
    function AddLabel(const Text: string; Top, Size: Integer; Bold: Boolean): TLabel;
    function AddLink(const Prefix, Text, Url: string; Top: Integer): TLabel;
    procedure IconPaint(Sender: TObject);
    procedure LinkClick(Sender: TObject);
  public
    constructor CreateIn(AParent: TWinControl);
    destructor Destroy; override;
  end;

implementation

uses
  ShellAPI, OfflineEngine;

const
  DEVELOPER = 'Brian Hoffman';
  WEBSITE = 'www.level103.com';
  WEBSITE_URL = 'https://www.level103.com';
  SOURCE = 'github.com/bhoffman49/offline-backup';
  SOURCE_URL = 'https://github.com/bhoffman49/offline-backup';

procedure AddAboutToSystemMenu(Wnd: HWND);
var
  Menu: HMENU;
begin
  Menu := GetSystemMenu(Wnd, False);
  if Menu = 0 then Exit;
  AppendMenuW(Menu, MF_SEPARATOR, 0, nil);
  AppendMenuW(Menu, MF_STRING, SC_ABOUTBOX, 'About Offline Backup...');
end;

procedure OpenUrl(Wnd: HWND; const Url: string);
begin
  ShellExecuteW(Wnd, 'open', PWideChar(UnicodeString(Url)), nil, nil, SW_SHOWNORMAL);
end;

procedure OpenWebsite(Wnd: HWND);
begin
  OpenUrl(Wnd, WEBSITE_URL);
end;

{ The guide is the resource HELPHTML; a browser needs a file, so it is written to the temporary folder first }
procedure OpenUserGuide(Wnd: HWND);
var
  Buf: array[0..MAX_PATH] of WideChar;
  Path: string;
  Res: TResourceStream;
begin
  if GetTempPathW(MAX_PATH, Buf) = 0 then Exit;
  Path := string(UnicodeString(PWideChar(@Buf[0]))) + 'OfflineBackup-Help.html';
  Res := TResourceStream.Create(HInstance, 'HELPHTML', RT_RCDATA);
  try
    Res.SaveToFile(Path);
  finally
    Res.Free;
  end;
  OpenUrl(Wnd, Path);
end;

function THelpPage.Scale(N: Integer): Integer;
begin
  {$IFDEF FPC}
  Result := MulDiv(N, Screen.PixelsPerInch, 96);
  {$ELSE}
  Result := MulDiv(N, CurrentPPI, 96);
  {$ENDIF}
end;

// LCL sizes a label only once the window is shown, so its Width is not known yet: measure the text instead
function THelpPage.TextWidthOf(L: TLabel): Integer;
{$IFDEF FPC}
var
  B: TBitmap;
begin
  B := TBitmap.Create;
  try
    B.Canvas.Font.Assign(L.Font);
    Result := B.Canvas.TextWidth(L.Caption);
  finally
    B.Free;
  end;
end;
{$ELSE}
begin
  Result := L.Width;
end;
{$ENDIF}

function THelpPage.AddLabel(const Text: string; Top, Size: Integer; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.Caption := Text;
  Result.Font.Size := Size;
  if Bold then Result.Font.Style := [fsBold];
  Result.Left := Scale(140);
  Result.Top := Scale(Top);
end;

// "Prefix" in the normal colour, then a link label just after it
function THelpPage.AddLink(const Prefix, Text, Url: string; Top: Integer): TLabel;
var
  P: TLabel;
begin
  P := AddLabel(Prefix, Top, 10, False);
  Result := AddLabel(Text, Top, 10, False);
  Result.Left := P.Left + TextWidthOf(P) + Scale(4);
  Result.Font.Color := clHotLight;
  Result.Font.Style := [fsUnderline];
  Result.Cursor := crHandPoint;
  Result.Hint := Url;
  Result.ShowHint := True;
  Result.OnClick := LinkClick;
end;

constructor THelpPage.CreateIn(AParent: TWinControl);
var
  L: TLabel;
begin
  inherited Create(AParent);
  Visible := False;
  Parent := AParent;                // first, so the sizes below follow its scaling
  Align := alClient;
  BevelOuter := bvNone;
  Caption := '';
  Font.Name := 'Segoe UI';
  {$IFNDEF FPC}
  ParentBackground := False;
  {$ENDIF}
  Color := clWindow;

  FIconBox := TPaintBox.Create(Self);
  FIconBox.Parent := Self;
  FIconBox.SetBounds(Scale(24), Scale(24), Scale(96), Scale(96));
  FIconBox.OnPaint := IconPaint;
  // the exe's own icon; Windows picks the nearest size it holds
  FIcon := LoadImage(HInstance, 'MAINICON', IMAGE_ICON, Scale(96), Scale(96), 0);

  AddLabel('Offline Backup ' + AppVersion, 20, 18, True);
  L := AddLabel('Copies the folders you choose to drives that stay unplugged.', 60, 10, False);
  L.Font.Color := clGrayText;
  AddLabel('Press F1 anywhere in the program for the user guide.', 92, 10, False);
  AddLabel('Developer: ' + DEVELOPER, 124, 10, False);
  AddLink('Website:', WEBSITE, WEBSITE_URL, 148);
  AddLink('Source code:', SOURCE, SOURCE_URL, 172);
  L := AddLabel('Free software under the MIT License.', 204, 9, False);
  L.Font.Color := clGrayText;
end;

destructor THelpPage.Destroy;
begin
  if FIcon <> 0 then DestroyIcon(FIcon);
  inherited;
end;

procedure THelpPage.IconPaint(Sender: TObject);
begin
  if FIcon <> 0 then
    DrawIconEx(FIconBox.Canvas.Handle, 0, 0, FIcon, FIconBox.Width, FIconBox.Height, 0, 0, DI_NORMAL);
end;

procedure THelpPage.LinkClick(Sender: TObject);
begin
  OpenUrl(Handle, (Sender as TLabel).Hint);
end;

end.
