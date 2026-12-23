unit Ribbon;

{ The main window's top: one tab per area (Backup, Drives, MD5 check, ...) and under it that area's commands, drawn
  here so the Delphi VCL and Lazarus LCL editions look the same.

  A command stands for a button, or for a tab sheet, of the area's page. The page goes on enabling, renaming and
  hiding its own buttons as before; the ribbon shows what they are at the moment and clicks them. The icons are
  RCDATA resources named CMD_<NAME>, multi-size .ico files from tools\make-command-icons.py. }

{$IFDEF FPC}{$mode delphi}{$H+}{$ENDIF}

interface

uses
  Windows, Messages, {$IFNDEF FPC}Types,{$ENDIF} SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls;

type
  TRibbonCommand = class
  private
    Tab, Group: Integer;
    Big: Boolean;
    FixedCaption: string;             // '' = the button's own caption
    Hint: string;
    Icon, GrayIcon: HICON;            // GrayIcon: while the command can not be used
    IconSize: Integer;
    Button: TButton;                  // one of these three says what a click does
    Pages: TPageControl;
    Sheet: TTabSheet;
    OnlyPages: TPageControl;          // shown only while OnlySheet is the sheet in front
    OnlySheet: TTabSheet;
    OnClick: TNotifyEvent;
    Bounds: TRect;
    function Caption: string;
    function Enabled: Boolean;
    function Checked: Boolean;
    function Visible: Boolean;
  public
    destructor Destroy; override;
  end;

  // Allow := False keeps the area shown now (it has unsaved changes the user wants to keep)
  TRibbonChangingEvent = procedure(Sender: TObject; NewIndex: Integer; var Allow: Boolean) of object;

  TRibbon = class(TCustomControl)
  private
    FTabs: array of record
      Caption: string;
      Bounds: TRect;
    end;
    FGroups: array of record
      Tab: Integer;
      Caption: string;
      Bounds: TRect;
    end;
    FCommands: TList;
    FItemIndex: Integer;
    FHotTab: Integer;
    FHot, FDown: TRibbonCommand;
    FFocusIndex: Integer;             // 0..tabs-1 = a tab, then the commands shown
    FKeyboard: Boolean;               // reached with the keyboard: show where the focus is
    FLocked: Boolean;
    FShown: string;                   // what was painted last (captions and states), to see when that changes
    FTimer: TTimer;
    FOnChange: TNotifyEvent;
    FOnChanging: TRibbonChangingEvent;
    function Scale(N: Integer): Integer;
    function Command(I: Integer): TRibbonCommand;
    function AddCommand(ABig: Boolean; const ACaption, AIcon, AHint: string): TRibbonCommand;
    procedure SetItemIndex(Value: Integer);
    procedure SetLocked(Value: Boolean);
    procedure SetFontTo(PointSize: Integer; Bold: Boolean);
    function TextWidth(const S: string): Integer;
    procedure DrawTextIn(const S: string; R: TRect; Color: TColor; Flags: Cardinal);
    function GroupVisible(G: Integer): Boolean;
    procedure Layout;
    procedure PaintCommand(C: TRibbonCommand);
    function State: string;
    procedure TimerTimer(Sender: TObject);
    function TabAt(X, Y: Integer): Integer;
    function CommandAt(X, Y: Integer): TRibbonCommand;
    procedure Run(C: TRibbonCommand);
    function FocusCommand(Index: Integer): TRibbonCommand;
    procedure MoveFocus(Delta: Integer);
    procedure Unhover;
    {$IFNDEF FPC}
    procedure CMMouseLeave(var Msg: TMessage); message CM_MOUSELEAVE;
    procedure WMGetDlgCode(var Msg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMEraseBkgnd(var Msg: TWMEraseBkgnd); message WM_ERASEBKGND;
    {$ENDIF}
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    {$IFDEF FPC}
    procedure MouseLeave; override;
    {$ENDIF}
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function PreferredHeight: Integer;
    // these build it, left to right: a tab, its groups, their commands (small ones stack three to a column)
    procedure AddTab(const Caption: string);
    procedure AddGroup(const Caption: string);
    procedure AddBig(Button: TButton; const IconName, Hint: string; const Caption: string = '');
    procedure AddSmall(Button: TButton; const IconName, Hint: string; const Caption: string = '');
    procedure AddSheet(Pages: TPageControl; Sheet: TTabSheet; const IconName, Hint: string);
    // the commands of the group added last show only while Sheet is in front
    procedure GroupOnlyWith(Pages: TPageControl; Sheet: TTabSheet);
    procedure AddEvent(Big: Boolean; const Caption, IconName: string; OnClick: TNotifyEvent; const Hint: string);
    // setting it calls OnChange too, so the area shown always follows the ribbon; ignored while Locked
    property ItemIndex: Integer read FItemIndex write SetItemIndex;
    // a page is open that wants an answer first (InWindow.pas): everything here is greyed
    property Locked: Boolean read FLocked write SetLocked;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnChanging: TRibbonChangingEvent read FOnChanging write FOnChanging;
  end;

// a page whose commands are in the ribbon: its own column of buttons goes, and so do its page control's tabs
procedure DressPage(Actions: TPanel; Pages: TPageControl);
// an area's background: white, like the ribbon (Area and the panels in it)
procedure WhiteArea(Area: TWinControl);

const
  // the light band behind the tabs, also used for the titles of pages (InWindow.pas); the teal of the icons
  RIBBON_STRIP = TColor($00F2F3EF);
  RIBBON_ACCENT = TColor($00685C12);

implementation

const
  TAB_HEIGHT = 34;                    // all sizes at 96 dpi
  BODY_HEIGHT = 92;
  BODY_TOP = TAB_HEIGHT + 4;
  ROW_HEIGHT = 23;
  ICON_SIZE = 32;
  SMALL_ICON_SIZE = 16;
  COLOR_HOT = TColor($00F6F4E9);
  COLOR_DOWN = TColor($00E9E4CC);
  COLOR_LINE = TColor($00D8D8D2);
  COLOR_TEXT = TColor($00242424);
  COLOR_MUTED = TColor($00707068);
  COLOR_DISABLED = TColor($00B2B2AC);

{ Loads the entry of a multi-size .ico resource that is nearest Size (the larger one on a tie); Actual is its size.
  Gray makes the faded version for a command that can't be used. Windows makes the icon (not TIcon): the LCL's icon reader garbles these 32-bit icons. }
function LoadCommandIcon(const Name: string; Size: Integer; Gray: Boolean; out Actual: Integer): HICON;
var
  Res: TResourceStream;
  Data: array of Byte;
  Count, I, Best, W, P: Integer;
  Dir: array of packed record
    Width, Height, Colors, Reserved: Byte;
    Planes, BitCount: Word;
    BytesInRes, Offset: Cardinal;
  end;
  Header: packed record
    Reserved, IconType, Count: Word;
  end;
begin
  Result := 0;
  Actual := 0;
  if FindResource(HInstance, PChar('CMD_' + UpperCase(Name)), RT_RCDATA) = 0 then Exit;
  Res := TResourceStream.Create(HInstance, 'CMD_' + UpperCase(Name), RT_RCDATA);
  try
    Res.ReadBuffer(Header, SizeOf(Header));
    Count := Header.Count;
    SetLength(Dir, Count);
    if Count > 0 then Res.ReadBuffer(Dir[0], Count * SizeOf(Dir[0]));
    Best := -1;
    for I := 0 to Count - 1 do
    begin
      W := Dir[I].Width;
      if W = 0 then W := 256;
      if (Best < 0) or (Abs(W - Size) < Abs(Dir[Best].Width - Size)) or
        ((Abs(W - Size) = Abs(Dir[Best].Width - Size)) and (W > Dir[Best].Width)) then Best := I;
    end;
    if Best < 0 then Exit;
    Actual := Dir[Best].Width;
    if Actual = 0 then Actual := 256;
    SetLength(Data, Dir[Best].BytesInRes);
    Res.Position := Dir[Best].Offset;
    Res.ReadBuffer(Data[0], Length(Data));
    if Gray then
      for I := 0 to Actual * Actual - 1 do
      begin
        P := 40 + I * 4;                    // after the bitmap header: blue, green, red, alpha
        W := 90 + (Data[P] * 11 + Data[P + 1] * 59 + Data[P + 2] * 30) * 165 div 25500;
        Data[P] := W;
        Data[P + 1] := W;
        Data[P + 2] := W;
        Data[P + 3] := Data[P + 3] * 45 div 100;
      end;
    Result := CreateIconFromResourceEx(@Data[0], Length(Data), True, $00030000, Actual, Actual, 0);
  finally
    Res.Free;
  end;
end;

procedure DressPage(Actions: TPanel; Pages: TPageControl);
{$IFNDEF FPC}
var
  I, Active: Integer;
{$ENDIF}
begin
  if Actions <> nil then Actions.Visible := False;
  if Pages = nil then Exit;
  {$IFDEF FPC}
  Pages.ShowTabs := False;
  Pages.BorderSpacing.Right := Pages.BorderSpacing.Left;
  {$ELSE}
  Active := Pages.ActivePageIndex;
  for I := 0 to Pages.PageCount - 1 do Pages.Pages[I].TabVisible := False;
  Pages.ActivePageIndex := Active;
  Pages.Margins.Right := Pages.Margins.Left;
  {$ENDIF}
end;

type
  TColorAccess = class(TWinControl);        // to reach the protected properties

procedure WhiteArea(Area: TWinControl);
var
  I: Integer;
begin
  if not (Area is TPageControl) and not (Area is TTabSheet) then
  begin
    {$IFNDEF FPC}
    TColorAccess(Area).ParentBackground := False;
    {$ENDIF}
    TColorAccess(Area).Color := clWindow;
  end;
  for I := 0 to Area.ControlCount - 1 do
    if (Area.Controls[I] is TCustomPanel) or (Area.Controls[I] is TPageControl) or
      (Area.Controls[I] is TTabSheet) then WhiteArea(TWinControl(Area.Controls[I]));
end;

{ TRibbonCommand }

destructor TRibbonCommand.Destroy;
begin
  if Icon <> 0 then DestroyIcon(Icon);
  if GrayIcon <> 0 then DestroyIcon(GrayIcon);
  inherited Destroy;
end;

function TRibbonCommand.Caption: string;
begin
  Result := FixedCaption;
  if Result <> '' then Exit;
  if Button <> nil then Result := Button.Caption
  else if Sheet <> nil then Result := Sheet.Caption;
  if Copy(Result, Length(Result) - 2, 3) = '...' then SetLength(Result, Length(Result) - 3);
end;

function TRibbonCommand.Enabled: Boolean;
begin
  Result := (Button = nil) or Button.Enabled;
end;

function TRibbonCommand.Checked: Boolean;
begin
  Result := (Sheet <> nil) and (Pages.ActivePage = Sheet);
end;

function TRibbonCommand.Visible: Boolean;
begin
  Result := ((Button = nil) or Button.Visible) and ((OnlySheet = nil) or (OnlyPages.ActivePage = OnlySheet));
end;

{ TRibbon }

constructor TRibbon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque] - [csDoubleClicks];
  FCommands := TList.Create;
  FItemIndex := -1;
  FHotTab := -1;
  TabStop := True;
  ShowHint := True;
  DoubleBuffered := True;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 100;
  FTimer.OnTimer := TimerTimer;
end;

destructor TRibbon.Destroy;
var
  I: Integer;
begin
  for I := 0 to FCommands.Count - 1 do TObject(FCommands[I]).Free;
  FCommands.Free;
  inherited Destroy;
end;

function TRibbon.Scale(N: Integer): Integer;
begin
  {$IFDEF FPC}
  Result := MulDiv(N, Screen.PixelsPerInch, 96);
  {$ELSE}
  Result := MulDiv(N, CurrentPPI, 96);
  {$ENDIF}
end;

function TRibbon.PreferredHeight: Integer;
begin
  Result := Scale(TAB_HEIGHT + BODY_HEIGHT);
end;

function TRibbon.Command(I: Integer): TRibbonCommand;
begin
  Result := TRibbonCommand(FCommands[I]);
end;

procedure TRibbon.AddTab(const Caption: string);
begin
  SetLength(FTabs, Length(FTabs) + 1);
  FTabs[High(FTabs)].Caption := Caption;
end;

procedure TRibbon.AddGroup(const Caption: string);
begin
  SetLength(FGroups, Length(FGroups) + 1);
  FGroups[High(FGroups)].Tab := High(FTabs);
  FGroups[High(FGroups)].Caption := Caption;
end;

function TRibbon.AddCommand(ABig: Boolean; const ACaption, AIcon, AHint: string): TRibbonCommand;
var
  Size: Integer;
begin
  Result := TRibbonCommand.Create;
  Result.Tab := High(FTabs);
  Result.Group := High(FGroups);
  Result.Big := ABig;
  Result.FixedCaption := ACaption;
  Result.Hint := AHint;
  if ABig then Size := Scale(ICON_SIZE) else Size := Scale(SMALL_ICON_SIZE);
  Result.Icon := LoadCommandIcon(AIcon, Size, False, Result.IconSize);
  Result.GrayIcon := LoadCommandIcon(AIcon, Size, True, Result.IconSize);
  FCommands.Add(Result);
end;

procedure TRibbon.AddBig(Button: TButton; const IconName, Hint, Caption: string);
var
  C: TRibbonCommand;
begin
  C := AddCommand(True, Caption, IconName, Hint);
  C.Button := Button;
end;

procedure TRibbon.AddSmall(Button: TButton; const IconName, Hint, Caption: string);
var
  C: TRibbonCommand;
begin
  C := AddCommand(False, Caption, IconName, Hint);
  C.Button := Button;
end;

procedure TRibbon.AddSheet(Pages: TPageControl; Sheet: TTabSheet; const IconName, Hint: string);
var
  C: TRibbonCommand;
begin
  C := AddCommand(False, '', IconName, Hint);
  C.Pages := Pages;
  C.Sheet := Sheet;
end;

procedure TRibbon.AddEvent(Big: Boolean; const Caption, IconName: string; OnClick: TNotifyEvent;
  const Hint: string);
var
  C: TRibbonCommand;
begin
  C := AddCommand(Big, Caption, IconName, Hint);
  C.OnClick := OnClick;
end;

procedure TRibbon.GroupOnlyWith(Pages: TPageControl; Sheet: TTabSheet);
var
  I: Integer;
begin
  for I := 0 to FCommands.Count - 1 do
    if Command(I).Group = High(FGroups) then
    begin
      Command(I).OnlyPages := Pages;
      Command(I).OnlySheet := Sheet;
    end;
end;

procedure TRibbon.SetItemIndex(Value: Integer);
var
  Allow: Boolean;
begin
  if FLocked or (Value < 0) or (Value > High(FTabs)) then Exit;
  Allow := True;
  if (Value <> FItemIndex) and Assigned(FOnChanging) then FOnChanging(Self, Value, Allow);
  if not Allow then Exit;
  FItemIndex := Value;
  FFocusIndex := Value;
  FHot := nil;
  FDown := nil;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TRibbon.SetLocked(Value: Boolean);
begin
  if FLocked = Value then Exit;
  FLocked := Value;
  FHot := nil;
  FDown := nil;
  FHotTab := -1;
  Invalidate;
end;

procedure TRibbon.SetFontTo(PointSize: Integer; Bold: Boolean);
begin
  Canvas.Font.Name := 'Segoe UI';
  Canvas.Font.Height := -MulDiv(PointSize, Scale(96), 72);
  if Bold then Canvas.Font.Style := [fsBold] else Canvas.Font.Style := [];
end;

function TRibbon.TextWidth(const S: string): Integer;
var
  W: UnicodeString;
  Size: TSize;
begin
  W := UnicodeString(S);
  Size.cx := 0;
  GetTextExtentPoint32W(Canvas.Handle, PWideChar(W), Length(W), Size);
  Result := Size.cx;
end;

procedure TRibbon.DrawTextIn(const S: string; R: TRect; Color: TColor; Flags: Cardinal);
var
  W: UnicodeString;
begin
  W := UnicodeString(S);
  Canvas.Font.Color := Color;
  Canvas.Brush.Style := bsClear;
  DrawTextW(Canvas.Handle, PWideChar(W), Length(W), R, Flags or DT_SINGLELINE or DT_NOPREFIX);
  Canvas.Brush.Style := bsSolid;
end;

{ A group none of whose commands is there at the moment is left out }
function TRibbon.GroupVisible(G: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if FGroups[G].Tab = FItemIndex then
    for I := 0 to FCommands.Count - 1 do
      if (Command(I).Group = G) and Command(I).Visible then Exit(True);
end;

{ Works out where the tabs, and the commands of the tab shown, are }
procedure TRibbon.Layout;
var
  I, G, X, Start, W, ColumnWidth, Row: Integer;
  C: TRibbonCommand;
begin
  SetFontTo(10, True);
  X := Scale(8);
  for I := 0 to High(FTabs) do
  begin
    W := TextWidth(FTabs[I].Caption) + Scale(32);
    FTabs[I].Bounds := Rect(X, Scale(4), X + W, Scale(TAB_HEIGHT));
    Inc(X, W + Scale(2));
  end;
  X := Scale(8);
  for G := 0 to High(FGroups) do
  begin
    FGroups[G].Bounds := Rect(0, 0, 0, 0);
    if not GroupVisible(G) then Continue;
    Start := X;
    Inc(X, Scale(6));
    Row := 0;
    ColumnWidth := 0;
    SetFontTo(9, False);
    for I := 0 to FCommands.Count - 1 do
    begin
      C := Command(I);
      if C.Group <> G then Continue;
      C.Bounds := Rect(0, 0, 0, 0);
      if not C.Visible then Continue;
      if C.Big or (Row = 3) then
      begin
        if Row > 0 then Inc(X, ColumnWidth + Scale(2));
        Row := 0;
        ColumnWidth := 0;
      end;
      if C.Big then
      begin
        W := TextWidth(C.Caption) + Scale(18);
        if W < Scale(68) then W := Scale(68);
        C.Bounds := Rect(X, Scale(BODY_TOP), X + W, Scale(BODY_TOP + 3 * ROW_HEIGHT));
        Inc(X, W + Scale(2));
      end
      else
      begin
        W := TextWidth(C.Caption) + Scale(42);
        C.Bounds := Rect(X, Scale(BODY_TOP + Row * ROW_HEIGHT), X + W, Scale(BODY_TOP + (Row + 1) * ROW_HEIGHT));
        if W > ColumnWidth then ColumnWidth := W;
        Inc(Row);
      end;
    end;
    if Row > 0 then Inc(X, ColumnWidth);
    Inc(X, Scale(6));
    SetFontTo(8, False);
    W := TextWidth(FGroups[G].Caption) + Scale(16);
    if X < Start + W then X := Start + W;
    FGroups[G].Bounds := Rect(Start, Scale(BODY_TOP), X, Height);
    Inc(X);
  end;
end;

procedure TRibbon.PaintCommand(C: TRibbonCommand);
var
  R, IconRect, TextRect: TRect;
  Active: Boolean;
  Color: TColor;
  Icon: HICON;
begin
  R := C.Bounds;
  Active := C.Enabled and not FLocked;
  if Active and (C = FDown) or C.Checked and not FLocked then Canvas.Brush.Color := COLOR_DOWN
  else if Active and (C = FHot) then Canvas.Brush.Color := COLOR_HOT
  else Canvas.Brush.Color := clWhite;
  Canvas.FillRect(R);
  if C.Big then
  begin
    IconRect := Rect(R.Left, R.Top + Scale(5), R.Right, R.Top + Scale(43));
    TextRect := Rect(R.Left, R.Top + Scale(46), R.Right, R.Bottom);
  end
  else
  begin
    IconRect := Rect(R.Left + Scale(5), R.Top, R.Left + Scale(27), R.Bottom);
    TextRect := Rect(R.Left + Scale(31), R.Top, R.Right, R.Bottom);
  end;
  if Active then Icon := C.Icon else Icon := C.GrayIcon;
  if Icon <> 0 then
    DrawIconEx(Canvas.Handle, (IconRect.Left + IconRect.Right - C.IconSize) div 2,
      (IconRect.Top + IconRect.Bottom - C.IconSize) div 2, Icon, C.IconSize, C.IconSize, 0, 0, DI_NORMAL);
  if Active then Color := COLOR_TEXT else Color := COLOR_DISABLED;
  SetFontTo(9, False);
  if C.Big then DrawTextIn(C.Caption, TextRect, Color, DT_CENTER or DT_TOP)
  else DrawTextIn(C.Caption, TextRect, Color, DT_LEFT or DT_VCENTER);
end;

procedure TRibbon.Paint;
var
  I: Integer;
  R: TRect;
  C: TRibbonCommand;
  Color: TColor;
begin
  Layout;
  FShown := State;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := RIBBON_STRIP;
  Canvas.FillRect(Rect(0, 0, Width, Scale(TAB_HEIGHT)));
  Canvas.Brush.Color := clWhite;
  Canvas.FillRect(Rect(0, Scale(TAB_HEIGHT), Width, Height));
  for I := 0 to High(FTabs) do
  begin
    R := FTabs[I].Bounds;
    if I = FItemIndex then
    begin
      Canvas.Brush.Color := clWhite;
      Canvas.FillRect(R);
      Canvas.Brush.Color := RIBBON_ACCENT;
      Canvas.FillRect(Rect(R.Left, R.Top, R.Right, R.Top + Scale(3)));
      Color := RIBBON_ACCENT;
    end
    else
    begin
      if I = FHotTab then
      begin
        Canvas.Brush.Color := COLOR_HOT;
        Canvas.FillRect(R);
      end;
      if FLocked then Color := COLOR_DISABLED else Color := COLOR_TEXT;
    end;
    SetFontTo(10, I = FItemIndex);
    DrawTextIn(FTabs[I].Caption, R, Color, DT_CENTER or DT_VCENTER);
  end;
  for I := 0 to FCommands.Count - 1 do
    if (Command(I).Tab = FItemIndex) and Command(I).Visible then PaintCommand(Command(I));
  for I := 0 to High(FGroups) do
    if GroupVisible(I) then
    begin
      R := FGroups[I].Bounds;
      SetFontTo(8, False);
      DrawTextIn(FGroups[I].Caption, Rect(R.Left, Height - Scale(20), R.Right, Height - Scale(3)), COLOR_MUTED,
        DT_CENTER or DT_VCENTER);
      Canvas.Pen.Color := COLOR_LINE;
      Canvas.MoveTo(R.Right, R.Top + Scale(2));
      Canvas.LineTo(R.Right, Height - Scale(6));
    end;
  Canvas.Pen.Color := COLOR_LINE;
  Canvas.MoveTo(0, Height - 1);
  Canvas.LineTo(Width, Height - 1);
  if Focused and FKeyboard and not FLocked then
  begin
    C := FocusCommand(FFocusIndex);
    if C <> nil then R := C.Bounds
    else if FFocusIndex <= High(FTabs) then R := FTabs[FFocusIndex].Bounds
    else Exit;
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Color := RIBBON_ACCENT;
    Canvas.Rectangle(R.Left, R.Top, R.Right, R.Bottom);
    Canvas.Brush.Style := bsSolid;
  end;
end;

{ What the commands shown look like now }
function TRibbon.State: string;
var
  I: Integer;
  C: TRibbonCommand;
begin
  Result := '';
  for I := 0 to FCommands.Count - 1 do
  begin
    C := Command(I);
    if (C.Tab = FItemIndex) and C.Visible then
      Result := Result + C.Caption + IntToStr(Ord(C.Enabled)) + IntToStr(Ord(C.Checked)) + '|'
    else Result := Result + '|';
  end;
end;

{ The pages switch their buttons on and off whenever they like: repaint when that shows }
procedure TRibbon.TimerTimer(Sender: TObject);
begin
  if Visible and (State <> FShown) then Invalidate;
end;

function TRibbon.TabAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(FTabs) do
    if PtInRect(FTabs[I].Bounds, Point(X, Y)) then Exit(I);
end;

function TRibbon.CommandAt(X, Y: Integer): TRibbonCommand;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FCommands.Count - 1 do
    if (Command(I).Tab = FItemIndex) and Command(I).Visible and PtInRect(Command(I).Bounds, Point(X, Y)) then
      Exit(Command(I));
end;

procedure TRibbon.Run(C: TRibbonCommand);
begin
  if FLocked or not C.Enabled or not C.Visible then Exit;
  if C.Sheet <> nil then C.Pages.ActivePage := C.Sheet
  else if C.Button <> nil then
  begin
    if Assigned(C.Button.OnClick) then C.Button.OnClick(C.Button);
  end
  else if Assigned(C.OnClick) then C.OnClick(Self);
  Invalidate;
end;

procedure TRibbon.Resize;
begin
  inherited Resize;
  Invalidate;
end;

procedure TRibbon.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  C: TRibbonCommand;
  T: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if FLocked then Exit;
  C := CommandAt(X, Y);
  T := TabAt(X, Y);
  if (C = FHot) and (T = FHotTab) then Exit;
  FHot := C;
  FHotTab := T;
  if C <> nil then Hint := C.Hint else Hint := '';
  Application.CancelHint;
  Invalidate;
end;

procedure TRibbon.Unhover;
begin
  FHot := nil;
  FHotTab := -1;
  Invalidate;
end;

{$IFDEF FPC}
procedure TRibbon.MouseLeave;
begin
  inherited MouseLeave;
  Unhover;
end;
{$ELSE}
procedure TRibbon.CMMouseLeave(var Msg: TMessage);
begin
  inherited;
  Unhover;
end;

procedure TRibbon.WMGetDlgCode(var Msg: TWMGetDlgCode);
begin
  Msg.Result := DLGC_WANTARROWS;
end;

procedure TRibbon.WMEraseBkgnd(var Msg: TWMEraseBkgnd);
begin
  Msg.Result := 1;
end;
{$ENDIF}

procedure TRibbon.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  T: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if FLocked or (Button <> mbLeft) then Exit;
  FKeyboard := False;
  T := TabAt(X, Y);
  if T >= 0 then ItemIndex := T
  else
  begin
    FDown := CommandAt(X, Y);
    Invalidate;
  end;
end;

procedure TRibbon.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  C: TRibbonCommand;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  C := FDown;
  FDown := nil;
  Invalidate;
  if (C <> nil) and (C = CommandAt(X, Y)) then Run(C);
end;

{ The command at place Index of the keyboard order, nil for a tab }
function TRibbon.FocusCommand(Index: Integer): TRibbonCommand;
var
  I, N: Integer;
begin
  Result := nil;
  N := Length(FTabs);
  if Index < N then Exit;
  for I := 0 to FCommands.Count - 1 do
    if (Command(I).Tab = FItemIndex) and Command(I).Visible then
    begin
      if N = Index then Exit(Command(I));
      Inc(N);
    end;
end;

procedure TRibbon.MoveFocus(Delta: Integer);
var
  I, Total: Integer;
  C: TRibbonCommand;
begin
  Total := Length(FTabs);
  while FocusCommand(Total) <> nil do Inc(Total);
  if Total = 0 then Exit;
  for I := 1 to Total do
  begin
    FFocusIndex := (FFocusIndex + Delta + Total) mod Total;
    C := FocusCommand(FFocusIndex);
    if (C = nil) or C.Enabled then Break;
  end;
  FKeyboard := True;
  Invalidate;
end;

procedure TRibbon.KeyDown(var Key: Word; Shift: TShiftState);
var
  C: TRibbonCommand;
begin
  inherited KeyDown(Key, Shift);
  if FLocked or (Shift <> []) then Exit;
  case Key of
    VK_LEFT, VK_UP: MoveFocus(-1);
    VK_RIGHT, VK_DOWN: MoveFocus(1);
    VK_SPACE, VK_RETURN:
      begin
        C := FocusCommand(FFocusIndex);
        if C <> nil then Run(C) else ItemIndex := FFocusIndex;
      end;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TRibbon.DoEnter;
begin
  inherited DoEnter;
  FKeyboard := GetKeyState(VK_LBUTTON) >= 0;     // not when a click brought the focus here
  FFocusIndex := FItemIndex;
  Invalidate;
end;

procedure TRibbon.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

end.
