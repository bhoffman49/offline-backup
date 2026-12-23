unit RestorePage;

{ The Restore tab: browse a plugged-in OFFLINE drive - its newest copy or a day's archive - tick files and folders,
  and put them back on the PC. Only shows and collects; the work and the safety rules are in the engine
  (RestoreEngine.inc). Built in code so the Delphi VCL and Lazarus LCL editions show the same. Its buttons are
  never seen themselves: the ribbon shows them (Ribbon.pas). }

{$IFDEF FPC}{$mode delphi}{$H+}{$ENDIF}

interface

uses
  Windows, SysUtils, Classes, {$IFNDEF FPC}UITypes,{$ENDIF} Graphics, Controls, Forms, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, OfflineEngine;

type
  TRestoreEvent = procedure(const Drive: TOfflineDrive; const Job: TRestoreJob) of object;

  TRestorePage = class(TPanel)
  private
    FDrives: TOfflineDriveArray;
    FInfo: TDriveInfo;
    FPoints: TRestorePoints;
    FItems: TDriveItems;                 // the rows of the list
    FTicks: TPathList;
    FFolder: string;                     // the folder shown, '' = the backup folders
    FSearch: TDriveSearch;
    FShowsFound: Boolean;                // the list shows what a search found
    FFilling: Boolean;
    FBusy: Boolean;
    FOnRestore: TRestoreEvent;
    ComboDrive, ComboPoint: TComboBox;
    EditFind: TEdit;
    LabelWhere, LabelNote, LabelTicked: TLabel;
    List: TListView;
    RadioOriginal, RadioFolder: TRadioButton;
    EditTarget: TEdit;
    ButtonBrowse: TButton;
    Timer: TTimer;
    function Scale(N: Integer): Integer;
    function AddLabel(AParent: TWinControl; const Text: string; Left, Top: Integer): TLabel;
    function AddCommand(const Caption: string; Click: TNotifyEvent): TButton;
    function Drive: Integer;
    function Point: string;
    procedure ShowDrive;
    procedure ShowPoint;
    procedure ShowFolder(const Rel: string);
    procedure Fill;
    procedure ShowTicks;
    procedure StopSearch;
    procedure UpdateButtons;
    procedure DriveChange(Sender: TObject);
    procedure PointChange(Sender: TObject);
    procedure ItemChecked(Sender: TObject; Item: TListItem);
    procedure ListDblClick(Sender: TObject);
    procedure ListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure FindKeyPress(Sender: TObject; var Key: Char);
    procedure FindChange(Sender: TObject);
    procedure TargetChange(Sender: TObject);
    procedure BrowseClick(Sender: TObject);
    procedure RestoreClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure FindClick(Sender: TObject);
    procedure UntickClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
  public
    // the commands, for the ribbon
    ButtonRestore, ButtonUntick, ButtonUp, ButtonOpen, ButtonFind: TButton;
    constructor CreateIn(AParent: TWinControl);
    destructor Destroy; override;
    procedure SetDrives(const Drives: TOfflineDriveArray);
    procedure SetBusy(Busy: Boolean);
    property OnRestore: TRestoreEvent read FOnRestore write FOnRestore;
  end;

implementation

function FileTimeText(Time: Int64): string;
var
  Utc, Local: TFileTime;
  S: TSystemTime;
begin
  Result := '';
  Utc.dwLowDateTime := DWORD(Time and $FFFFFFFF);
  Utc.dwHighDateTime := DWORD(Time shr 32);
  if FileTimeToLocalFileTime(Utc, Local) and FileTimeToSystemTime(Local, S) then
    Result := FormatDateTime('yyyy-mm-dd hh:nn', SystemTimeToDateTime(S));
end;

function TRestorePage.Scale(N: Integer): Integer;
begin
  {$IFDEF FPC}
  Result := MulDiv(N, Screen.PixelsPerInch, 96);
  {$ELSE}
  Result := MulDiv(N, CurrentPPI, 96);
  {$ENDIF}
end;

function TRestorePage.AddLabel(AParent: TWinControl; const Text: string; Left, Top: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Caption := Text;
  Result.Left := Scale(Left);
  Result.Top := Scale(Top);
end;

function TRestorePage.AddCommand(const Caption: string; Click: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Visible := True;
  Result.Caption := Caption;
  Result.OnClick := Click;
end;

constructor TRestorePage.CreateIn(AParent: TWinControl);
var
  Top, Bottom: TPanel;

  function AddPanel(H: Integer; AAlign: TAlign): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := Self;
    Result.Height := Scale(H);
    Result.Align := AAlign;
    Result.BevelOuter := bvNone;
    Result.Caption := '';
  end;

  procedure AddColumn(const Text: string; W: Integer; Right: Boolean);
  begin
    with List.Columns.Add do
    begin
      Caption := Text;
      Width := Scale(W);
      if Right then Alignment := taRightJustify;
    end;
  end;

begin
  inherited Create(AParent);
  Visible := False;
  Parent := AParent;                     // first, so the sizes below follow its scaling
  Width := Scale(900);                   // the anchors below count from here
  Align := alClient;
  BevelOuter := bvNone;
  Caption := '';

  Top := AddPanel(98, alTop);
  Top.Width := Scale(900);
  AddLabel(Top, 'Drive:', 12, 14);
  ComboDrive := TComboBox.Create(Self);
  ComboDrive.Parent := Top;
  ComboDrive.Style := csDropDownList;
  ComboDrive.SetBounds(Scale(60), Scale(10), Scale(160), Scale(23));
  ComboDrive.OnChange := DriveChange;
  AddLabel(Top, 'Copy from:', 240, 14);
  ComboPoint := TComboBox.Create(Self);
  ComboPoint.Parent := Top;
  ComboPoint.Style := csDropDownList;
  ComboPoint.SetBounds(Scale(312), Scale(10), Scale(210), Scale(23));
  ComboPoint.OnChange := PointChange;
  AddLabel(Top, 'Find:', 542, 14);
  EditFind := TEdit.Create(Self);
  EditFind.Parent := Top;
  EditFind.SetBounds(Scale(580), Scale(10), Top.ClientWidth - Scale(592), Scale(23));
  EditFind.Anchors := [akLeft, akTop, akRight];
  EditFind.OnKeyPress := FindKeyPress;
  EditFind.OnChange := FindChange;
  LabelNote := AddLabel(Top, '', 12, 44);
  LabelWhere := AddLabel(Top, '', 12, 70);
  LabelWhere.Font.Style := [fsBold];

  Bottom := AddPanel(104, alBottom);
  Bottom.Width := Scale(900);
  LabelTicked := AddLabel(Bottom, '', 12, 10);
  LabelTicked.Font.Style := [fsBold];
  RadioOriginal := TRadioButton.Create(Self);
  RadioOriginal.Parent := Bottom;
  RadioOriginal.SetBounds(Scale(12), Scale(36), Scale(420), Scale(20));
  RadioOriginal.Caption := 'Put them back where they came from';
  RadioOriginal.OnClick := TargetChange;
  RadioFolder := TRadioButton.Create(Self);
  RadioFolder.Parent := Bottom;
  RadioFolder.SetBounds(Scale(12), Scale(66), Scale(170), Scale(20));
  RadioFolder.Caption := 'Put them in this folder:';
  RadioFolder.Checked := True;           // the careful choice: nothing on the PC can be in the way there
  RadioFolder.OnClick := TargetChange;
  EditTarget := TEdit.Create(Self);
  EditTarget.Parent := Bottom;
  EditTarget.SetBounds(Scale(186), Scale(64), Bottom.ClientWidth - Scale(302), Scale(23));
  EditTarget.Anchors := [akLeft, akTop, akRight];
  EditTarget.OnChange := TargetChange;
  ButtonBrowse := TButton.Create(Self);
  ButtonBrowse.Parent := Bottom;
  ButtonBrowse.SetBounds(Bottom.ClientWidth - Scale(104), Scale(62), Scale(92), Scale(27));
  ButtonBrowse.Anchors := [akTop, akRight];
  ButtonBrowse.Caption := 'Browse...';
  ButtonBrowse.OnClick := BrowseClick;

  List := TListView.Create(Self);
  List.Parent := Self;
  List.Align := alClient;
  {$IFDEF FPC}
  List.BorderSpacing.Left := Scale(12);
  List.BorderSpacing.Right := Scale(12);
  {$ELSE}
  List.AlignWithMargins := True;
  List.Margins.SetBounds(Scale(12), 0, Scale(12), 0);
  {$ENDIF}
  List.ViewStyle := vsReport;
  List.ReadOnly := True;
  List.RowSelect := True;
  List.HideSelection := False;
  List.Checkboxes := True;
  AddColumn('Name', 330, False);
  AddColumn('Size', 90, True);
  AddColumn('Changed', 130, False);
  AddColumn('Came from', 310, False);
  List.OnItemChecked := ItemChecked;
  List.OnDblClick := ListDblClick;
  List.OnKeyDown := ListKeyDown;
  List.OnSelectItem := ListSelect;

  ButtonRestore := AddCommand('Restore', RestoreClick);
  ButtonUntick := AddCommand('Untick all', UntickClick);
  ButtonUp := AddCommand('Up one folder', UpClick);
  ButtonOpen := AddCommand('Open folder', OpenClick);
  ButtonFind := AddCommand('Find', FindClick);

  Timer := TTimer.Create(Self);
  Timer.Enabled := False;
  Timer.Interval := 200;
  Timer.OnTimer := TimerTimer;
  ShowDrive;
end;

destructor TRestorePage.Destroy;
begin
  StopSearch;
  inherited Destroy;
end;

function TRestorePage.Drive: Integer;
begin
  Result := ComboDrive.ItemIndex;
  if Result > High(FDrives) then Result := -1;
end;

function TRestorePage.Point: string;
begin
  Result := '';
  if (ComboPoint.ItemIndex > 0) and (ComboPoint.ItemIndex <= High(FPoints)) then
    Result := FPoints[ComboPoint.ItemIndex].Folder;
end;

{ The drives plugged in now; what is open on this page stays when its drive is still there }
procedure TRestorePage.SetDrives(const Drives: TOfflineDriveArray);
var
  I, Select: Integer;
  Keep: Boolean;
begin
  Select := -1;
  if Drive >= 0 then
    for I := 0 to High(Drives) do
      if (Drives[I].Root = FDrives[Drive].Root) and (Drives[I].VolLabel = FDrives[Drive].VolLabel) then Select := I;
  Keep := Select >= 0;
  if (Select < 0) and (Length(Drives) > 0) then Select := 0;
  FDrives := Copy(Drives);
  ComboDrive.Items.Clear;
  for I := 0 to High(FDrives) do
    ComboDrive.Items.Add(FDrives[I].VolLabel + ' (' + Copy(FDrives[I].Root, 1, 2) + ')');
  ComboDrive.ItemIndex := Select;
  // a copy just made can have added today's archive
  if Keep and (Length(RestorePoints(FDrives[Select].Root)) = Length(FPoints)) then UpdateButtons
  else ShowDrive;
end;

procedure TRestorePage.SetBusy(Busy: Boolean);
begin
  FBusy := Busy;
  UpdateButtons;
end;

procedure TRestorePage.ShowDrive;
var
  I: Integer;
begin
  StopSearch;
  FPoints := nil;
  FInfo := Default(TDriveInfo);
  ComboPoint.Items.Clear;
  if Drive >= 0 then
  begin
    ReadDriveInfo(FDrives[Drive].Root, FInfo);
    FPoints := RestorePoints(FDrives[Drive].Root);
    ComboPoint.Items.Add('The newest copy');
    for I := 1 to High(FPoints) do
      ComboPoint.Items.Add('Archive of ' + FormatDateTime('d mmm yyyy', FPoints[I].Day));
    ComboPoint.ItemIndex := 0;
  end;
  ShowPoint;
end;

{ Another drive or date: other files, so the ticks go }
procedure TRestorePage.ShowPoint;
begin
  FTicks := nil;
  if Drive < 0 then LabelNote.Caption := 'Plug in an OFFLINE drive to get files back from it.'
  else if Point = '' then LabelNote.Caption := 'Your folders as they were at the last copy. Tick what you want back; ' +
    'double-click a folder to look inside.'
  else LabelNote.Caption := 'Only the files that were replaced or deleted that day, as they were before - not a full copy.';
  ShowFolder('');
end;

procedure TRestorePage.ShowFolder(const Rel: string);
begin
  StopSearch;
  FShowsFound := False;
  FFolder := Rel;
  FItems := nil;
  if Drive >= 0 then
  begin
    Screen.Cursor := crHourGlass;
    try
      FItems := ListDriveFolder(FDrives[Drive].Root, Point, Rel);
    finally
      Screen.Cursor := crDefault;
    end;
  end;
  if Drive < 0 then LabelWhere.Caption := ''
  else if Rel <> '' then LabelWhere.Caption := Rel
  else if Length(FItems) = 0 then LabelWhere.Caption := 'Nothing here.'
  else LabelWhere.Caption := 'Backup folders';
  Fill;
end;

procedure TRestorePage.Fill;
var
  I: Integer;
  Item: TListItem;
begin
  FFilling := True;
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for I := 0 to High(FItems) do
    begin
      Item := List.Items.Add;
      Item.Caption := FItems[I].Name;
      if FItems[I].IsFolder then Item.SubItems.Add('folder') else Item.SubItems.Add(FormatSize(FItems[I].Size));
      Item.SubItems.Add(FileTimeText(FItems[I].Time));
      Item.SubItems.Add(OriginalPath(FInfo, FItems[I].Rel));
    end;
  finally
    List.Items.EndUpdate;
    FFilling := False;
  end;
  ShowTicks;
end;

{ The boxes, after the ticks changed. A folder with only some of its files ticked says so by its size }
procedure TRestorePage.ShowTicks;
var
  I: Integer;
  State: TTickState;
  S: string;
begin
  FFilling := True;
  try
    for I := 0 to List.Items.Count - 1 do
    begin
      State := TickState(FTicks, FItems[I].Rel);
      if List.Items[I].Checked <> (State = tsOn) then List.Items[I].Checked := State = tsOn;
      if FItems[I].IsFolder then
      begin
        if State = tsSome then S := 'some ticked' else S := 'folder';
        if List.Items[I].SubItems[0] <> S then List.Items[I].SubItems[0] := S;
      end;
    end;
  finally
    FFilling := False;
  end;
  if Length(FTicks) = 0 then LabelTicked.Caption := 'Nothing ticked yet.'
  else if Length(FTicks) = 1 then LabelTicked.Caption := 'To restore: ' + FTicks[0]
  else LabelTicked.Caption := 'To restore: ' + FormatFloat('#,##0', Length(FTicks)) + ' files and folders';
  UpdateButtons;
end;

procedure TRestorePage.UpdateButtons;
var
  Folder: Boolean;
begin
  Folder := (List.ItemIndex >= 0) and (List.ItemIndex <= High(FItems)) and FItems[List.ItemIndex].IsFolder;
  ButtonRestore.Enabled := not FBusy and (Drive >= 0) and (Length(FTicks) > 0) and
    (RadioOriginal.Checked or (Trim(EditTarget.Text) <> ''));
  ButtonUntick.Enabled := Length(FTicks) > 0;
  ButtonUp.Enabled := (FFolder <> '') or FShowsFound;
  ButtonOpen.Enabled := Folder;
  ButtonFind.Enabled := (FSearch <> nil) or (Drive >= 0) and (Trim(EditFind.Text) <> '');
  if FSearch <> nil then ButtonFind.Caption := 'Stop looking' else ButtonFind.Caption := 'Find';
  EditTarget.Enabled := RadioFolder.Checked;
  ButtonBrowse.Enabled := RadioFolder.Checked;
end;

procedure TRestorePage.DriveChange(Sender: TObject);
begin
  ShowDrive;
end;

procedure TRestorePage.PointChange(Sender: TObject);
begin
  ShowPoint;
end;

procedure TRestorePage.ItemChecked(Sender: TObject; Item: TListItem);
begin
  if FFilling or (Item = nil) or (Item.Index > High(FItems)) or (Drive < 0) then Exit;
  SetTick(FTicks, FDrives[Drive].Root, Point, FItems[Item.Index].Rel, Item.Checked);
  ShowTicks;
end;

procedure TRestorePage.ListDblClick(Sender: TObject);
begin
  OpenClick(Sender);
end;

procedure TRestorePage.ListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Shift <> [] then Exit;
  if Key = VK_RETURN then OpenClick(Sender)
  else if Key = VK_BACK then UpClick(Sender)
  else Exit;
  Key := 0;
end;

procedure TRestorePage.ListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not FFilling then UpdateButtons;
end;

procedure TRestorePage.OpenClick(Sender: TObject);
begin
  if (List.ItemIndex < 0) or (List.ItemIndex > High(FItems)) or not FItems[List.ItemIndex].IsFolder then Exit;
  ShowFolder(FItems[List.ItemIndex].Rel);
end;

procedure TRestorePage.UpClick(Sender: TObject);
var
  I: Integer;
  Rel, Was: string;
begin
  if FShowsFound then                    // back from a search to the folder shown before
  begin
    ShowFolder(FFolder);
    Exit;
  end;
  if FFolder = '' then Exit;
  Was := FFolder;
  Rel := ExtractFileDir(Was);
  if Pos('\', Rel) = 0 then Rel := '';   // above C-mirror\Documents is the list of backup folders
  ShowFolder(Rel);
  for I := 0 to High(FItems) do
    if FItems[I].Rel = Was then List.ItemIndex := I;
  UpdateButtons;
end;

procedure TRestorePage.FindKeyPress(Sender: TObject; var Key: Char);
begin
  if Key <> #13 then Exit;
  Key := #0;
  if FSearch = nil then FindClick(Sender);
end;

procedure TRestorePage.FindChange(Sender: TObject);
begin
  UpdateButtons;
end;

procedure TRestorePage.FindClick(Sender: TObject);
begin
  if FSearch <> nil then
  begin
    FSearch.Terminate;                   // the timer then shows what it found so far
    Exit;
  end;
  if (Drive < 0) or (Trim(EditFind.Text) = '') then Exit;
  FSearch := TDriveSearch.Create(FDrives[Drive].Root, Point, EditFind.Text);
  FSearch.Start;
  LabelWhere.Caption := 'Looking for "' + Trim(EditFind.Text) + '" ...';
  Timer.Enabled := True;
  UpdateButtons;
end;

procedure TRestorePage.StopSearch;
begin
  Timer.Enabled := False;
  if FSearch = nil then Exit;
  FSearch.Terminate;
  FSearch.WaitFor;
  FreeAndNil(FSearch);
end;

procedure TRestorePage.TimerTimer(Sender: TObject);
var
  Full: Boolean;
begin
  if (FSearch = nil) or not FSearch.Finished then Exit;
  FItems := FSearch.Found;
  Full := FSearch.Full;
  StopSearch;
  FShowsFound := True;
  LabelWhere.Caption := FormatFloat('#,##0', Length(FItems)) + ' found for "' + Trim(EditFind.Text) + '"';
  if Full then LabelWhere.Caption := 'The first ' + LabelWhere.Caption + ' - type more of the name to narrow it down';
  Fill;
end;

procedure TRestorePage.UntickClick(Sender: TObject);
begin
  FTicks := nil;
  ShowTicks;
end;

procedure TRestorePage.TargetChange(Sender: TObject);
begin
  UpdateButtons;
end;

procedure TRestorePage.BrowseClick(Sender: TObject);
{$IFDEF FPC}
var
  D: TSelectDirectoryDialog;
begin
  D := TSelectDirectoryDialog.Create(Self);
  try
    D.InitialDir := EditTarget.Text;
    if D.Execute then EditTarget.Text := D.FileName;
  finally
    D.Free;
  end;
end;
{$ELSE}
var
  D: TFileOpenDialog;
begin
  D := TFileOpenDialog.Create(Self);
  try
    D.Options := [fdoPickFolders, fdoPathMustExist];
    D.DefaultFolder := EditTarget.Text;
    if D.Execute then EditTarget.Text := D.FileName;
  finally
    D.Free;
  end;
end;
{$ENDIF}

procedure TRestorePage.RestoreClick(Sender: TObject);
var
  Job: TRestoreJob;
  Problem: string;
begin
  if FBusy or (Drive < 0) or (Length(FTicks) = 0) then Exit;
  Job := Default(TRestoreJob);
  Job.Point := Point;
  Job.Rels := Copy(FTicks);
  if RadioFolder.Checked then
  begin
    Job.TargetFolder := NormalizeSourcePath(EditTarget.Text);
    if (Pos(':\', string(Job.TargetFolder)) <> 2) and (Copy(string(Job.TargetFolder), 1, 2) <> '\\') then
      Problem := 'Type the whole path of the folder, such as D:\Restored, or use Browse.'
    else
      Problem := RestoreTargetProblem(FDrives[Drive].Root, Job.TargetFolder);
    if Problem <> '' then
    begin
      MessageDlg(Problem, mtInformation, [mbOK], 0);
      Exit;
    end;
  end;
  if Assigned(FOnRestore) then FOnRestore(FDrives[Drive], Job);
end;

end.
