unit PreviewForm;

{ Preview page of the Lazarus/LCL edition: after the dry run and before anything on the drive changes, shows what
  the copy will add, update and delete, and asks Copy or Cancel. Modelled on ViceVersa's "Preview: Synchronization".
  The Delphi edition has the same form in ..\delphi\PreviewForm.pas. }

{$mode delphi}{$H+}

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, Dialogs, StdCtrls, ComCtrls,
  OfflineEngine, InWindow;

type
  TFormPreview = class(TForm)
    LabelDrive: TLabel;
    LabelBanner: TLabel;
    LabelWarning: TLabel;
    ListSummary: TListView;
    LabelFiles: TLabel;
    ListFiles: TListView;
    CheckAlways: TCheckBox;
    ButtonCopy: TButton;
    ButtonCancel: TButton;
    procedure ListSummarySelectItem(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure ListFilesData(Sender: TObject; Item: TListItem);
  private
    FItems: TPreviewItems;
    FRestore: Boolean;            // files going to the PC, not a copy to the drive
    FNew: Integer;                // a restore: files that are not on the PC
    FLayouts: Integer;            // how many times Resize has run
    FShown: array of Integer;     // indexes into FItems for the rows of ListFiles
    procedure ShowKind(Row: Integer);
    procedure PageShown(Sender: TObject);
    procedure ReplaceClick(Sender: TObject);
    procedure DressForRestore(const P: TCopyPreview);
  protected
    procedure Resize; override;
  public
    // True = Copy (or Restore). Always: the "show before every copy" tick box, in and out; for a restore it is
    // the "replace the files that differ" one
    class function Execute(AOwner: TComponent; const P: TCopyPreview; var Always: Boolean): Boolean;
  end;

implementation

{$R *.lfm}

const
  KindShort: array[TPreviewKind] of string = ('add', 'update', 'move', 'delete', 'add folder', 'delete folder',
    'take off', 'same');

class function TFormPreview.Execute(AOwner: TComponent; const P: TCopyPreview; var Always: Boolean): Boolean;
var
  F: TFormPreview;
  K: TPreviewKind;
  Count: array[TPreviewKind] of Integer;
  Bytes: array[TPreviewKind] of Int64;
  I: Integer;
  Item: TListItem;
begin
  F := TFormPreview.Create(AOwner);
  try
    F.FItems := P.Items;
    F.LabelDrive.Caption := P.Drive + '  -  what this copy will change on the drive';
    if Length(P.Items) = 0 then
      F.LabelBanner.Caption := 'No files or folders need to be copied or deleted.'
    else
      F.LabelBanner.Caption := 'Nothing on the drive has been changed yet. Click Copy to go ahead, or a line in the list to see its files.';
    // the safety check and/or the folders whose archive is switched off (the text is the engine's)
    F.LabelWarning.Caption := PreviewWarningText(P);
    F.LabelWarning.Visible := F.LabelWarning.Caption <> '';

    for K := Low(TPreviewKind) to High(TPreviewKind) do
    begin
      Count[K] := 0;
      Bytes[K] := 0;
    end;
    for I := 0 to High(P.Items) do
    begin
      Inc(Count[P.Items[I].Kind]);
      if P.Items[I].Size > 0 then Inc(Bytes[P.Items[I].Kind], P.Items[I].Size);
    end;
    // one row per kind (the "take off" row only when there is one), then "All changes"
    for K := Low(TPreviewKind) to High(TPreviewKind) do
    begin
      if (K in [pkFolderRemove, pkSame]) and (Count[K] = 0) then Continue;
      if P.Restore and not (K in [pkAdd, pkUpdate, pkSame]) then Continue;
      Item := F.ListSummary.Items.Add;
      if P.Restore and (K = pkAdd) then Item.Caption := 'New on the PC'
      else if P.Restore and (K = pkUpdate) then Item.Caption := 'Already there, in another version'
      else if (K = pkDelete) and (P.NoArchive = '') then Item.Caption := PreviewKindText(K) + ' (moved to the archive)'
      else Item.Caption := PreviewKindText(K);
      Item.SubItems.Add(FormatFloat('#,##0', Count[K]));
      if K in [pkDirAdd, pkDirDelete, pkFolderRemove] then Item.SubItems.Add('-')
      else Item.SubItems.Add(FormatSize(Bytes[K]));
      Item.Data := Pointer(Ord(K) + 1);
    end;
    Item := F.ListSummary.Items.Add;
    if P.Restore then Item.Caption := 'All files' else Item.Caption := 'All changes';
    Item.SubItems.Add(FormatFloat('#,##0', Length(P.Items)));
    Item.SubItems.Add('');
    Item.Data := nil;
    F.ListSummary.ItemIndex := F.ListSummary.Items.Count - 1;
    F.ShowKind(F.ListSummary.Items.Count - 1);

    F.OnShow := F.PageShown;
    F.CheckAlways.Checked := Always;
    F.FNew := Count[pkAdd];
    if P.Restore then F.DressForRestore(P);
    Result := ShowInWindow(F, AOwner, True, F.ButtonCopy) = mrOk;
    Always := F.CheckAlways.Checked;
  finally
    F.Free;
  end;
end;

{ The same page for a restore: other words, and the tick says whether files on the PC may be replaced }
procedure TFormPreview.DressForRestore(const P: TCopyPreview);
var
  I, Other: Integer;
begin
  FRestore := True;
  Other := 0;
  for I := 0 to High(FItems) do
    if FItems[I].Kind = pkUpdate then Inc(Other);
  Caption := 'Check this restore before it starts';
  if P.Target = '' then LabelDrive.Caption := 'From ' + P.Drive + ' back to where the files came from'
  else LabelDrive.Caption := 'From ' + P.Drive + ' to ' + P.Target;
  if (FNew = 0) and (Other = 0) then
    LabelBanner.Caption := 'All these files are on the PC already. There is nothing to restore.'
  else LabelBanner.Caption := 'Nothing on the PC has been changed yet. Click Restore to go ahead, or a line in the list to see its files.';
  if Other > 0 then
    LabelWarning.Caption := FormatFloat('#,##0', Other) + ' file(s) are on the PC in another version. They are left ' +
      'as they are, unless you tick Replace below. A replaced file is gone for good.';
  LabelWarning.Visible := Other > 0;
  ListSummary.Columns[0].Caption := 'On the PC';
  ListFiles.Columns[0].Caption := 'On the PC';
  ListFiles.Columns[2].Caption := 'Goes to';
  CheckAlways.Caption := 'Replace the files that are on the PC in another version';
  CheckAlways.Visible := Other > 0;
  CheckAlways.OnClick := ReplaceClick;
  ButtonCopy.Caption := 'Restore';
  ReplaceClick(nil);
end;

procedure TFormPreview.ReplaceClick(Sender: TObject);
begin
  ButtonCopy.Enabled := (FNew > 0) or CheckAlways.Checked;
end;

{ The lists get new windows when the form goes into the main window; the file list loses its line count then }
procedure TFormPreview.PageShown(Sender: TObject);
begin
  Resize;
  ListSummary.ItemIndex := ListSummary.Items.Count - 1;
  ShowKind(ListSummary.ItemIndex);
end;

{ From the top: the text, the warning if there is one, the buttons (up here, where they are seen first), the tick box and
  the two lists. The summary is as high as its lines need, but the file list keeps at least a good third of the room }
procedure TFormPreview.Resize;
var
  Y, H, W, Room, Gap, Layout: Integer;
  R: TRect;
begin
  inherited Resize;
  if (ListFiles = nil) or (ButtonCancel = nil) or (Parent = nil) then Exit;
  // showing the lists can resize the page in the middle of this; the newer run then has it right
  Inc(FLayouts);
  Layout := FLayouts;
  Gap := MulDiv(8, PixelsPerInch, 96);
  Y := LabelWarning.Top + Gap div 2;
  if LabelWarning.Caption <> '' then Y := LabelWarning.Top + LabelWarning.Height + Gap;
  ButtonCopy.Top := Y;
  ButtonCancel.Top := Y;
  Inc(Y, ButtonCopy.Height + Gap);
  if CheckAlways.Visible then
  begin
    CheckAlways.Top := Y;
    Inc(Y, CheckAlways.Height + Gap);
  end;
  W := ClientWidth - 2 * ListSummary.Left;
  Room := ClientHeight - Y - LabelFiles.Height - 3 * Gap;
  if Room < 80 then Exit;
  H := MulDiv(180, PixelsPerInch, 96);
  if ListSummary.HandleAllocated and (ListSummary.Items.Count > 0) then
  begin
    R := ListSummary.Items[0].DisplayRect(drBounds);
    if R.Bottom > R.Top then H := R.Top + ListSummary.Items.Count * (R.Bottom - R.Top) + Gap;
  end;
  if Layout <> FLayouts then Exit;
  if H > Room * 6 div 10 then H := Room * 6 div 10;
  ListSummary.SetBounds(ListSummary.Left, Y, W, H);
  if Layout <> FLayouts then Exit;
  LabelFiles.Top := Y + H + Gap;
  Y := LabelFiles.Top + LabelFiles.Height + Gap div 2;
  ListFiles.SetBounds(ListFiles.Left, Y, W, ClientHeight - Y - Gap);
end;

{ Fills the file list with the changes of the summary row Row (its Data is kind + 1, nil for all) }
procedure TFormPreview.ShowKind(Row: Integer);
var
  I, N, K: Integer;
begin
  if (Row < 0) or (Row >= ListSummary.Items.Count) then Exit;
  K := Integer(NativeInt(ListSummary.Items[Row].Data)) - 1;
  SetLength(FShown, Length(FItems));
  N := 0;
  for I := 0 to High(FItems) do
    if (K < 0) or (Ord(FItems[I].Kind) = K) then
    begin
      FShown[N] := I;
      Inc(N);
    end;
  SetLength(FShown, N);
  LabelFiles.Caption := ListSummary.Items[Row].Caption + ':';
  ListFiles.Items.Count := N;
  ListFiles.Invalidate;
end;

procedure TFormPreview.ListSummarySelectItem(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then ShowKind(Item.Index);
end;

procedure TFormPreview.ListFilesData(Sender: TObject; Item: TListItem);
var
  It: TPreviewItem;
begin
  if Item.Index > High(FShown) then Exit;
  It := FItems[FShown[Item.Index]];
  Item.SubItems.Clear;
  if FRestore and (It.Kind = pkAdd) then Item.Caption := 'not there'
  else if FRestore and (It.Kind = pkUpdate) then Item.Caption := It.From      // newer or older
  else Item.Caption := KindShort[It.Kind];
  Item.SubItems.Add(It.Folder);
  if It.Kind = pkMove then Item.SubItems.Add(It.From + '  ->  ' + It.Rel)
  else Item.SubItems.Add(It.Rel);
  if It.Size < 0 then Item.SubItems.Add('') else Item.SubItems.Add(FormatSize(It.Size));
end;

end.
