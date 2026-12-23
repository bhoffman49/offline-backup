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
    FShown: array of Integer;     // indexes into FItems for the rows of ListFiles
    procedure ShowKind(Row: Integer);
    procedure PageShown(Sender: TObject);
  protected
    procedure Resize; override;
  public
    // True = Copy. Always: the "show before every copy" tick box, in and out
    class function Execute(AOwner: TComponent; const P: TCopyPreview; var Always: Boolean): Boolean;
  end;

implementation

{$R *.lfm}

const
  KindShort: array[TPreviewKind] of string = ('add', 'update', 'move', 'delete', 'add folder', 'delete folder',
    'take off');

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
      F.LabelBanner.Caption := 'Nothing on the drive has been changed yet. Click a line to see its files.';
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
      if (K = pkFolderRemove) and (Count[K] = 0) then Continue;
      Item := F.ListSummary.Items.Add;
      Item.Caption := PreviewKindText(K);
      Item.SubItems.Add(FormatFloat('#,##0', Count[K]));
      if K in [pkDirAdd, pkDirDelete, pkFolderRemove] then Item.SubItems.Add('-')
      else Item.SubItems.Add(FormatSize(Bytes[K]));
      Item.Data := Pointer(Ord(K) + 1);
    end;
    Item := F.ListSummary.Items.Add;
    Item.Caption := 'All changes';
    Item.SubItems.Add(FormatFloat('#,##0', Length(P.Items)));
    Item.SubItems.Add('');
    Item.Data := nil;
    F.ListSummary.ItemIndex := F.ListSummary.Items.Count - 1;
    F.ShowKind(F.ListSummary.Items.Count - 1);

    F.OnShow := F.PageShown;
    F.CheckAlways.Checked := Always;
    Result := ShowInWindow(F, AOwner, True, F.ButtonCopy) = mrOk;
    Always := F.CheckAlways.Checked;
  finally
    F.Free;
  end;
end;

{ The lists get new windows when the form goes into the main window; the file list loses its line count then }
procedure TFormPreview.PageShown(Sender: TObject);
begin
  Resize;
  ListSummary.ItemIndex := ListSummary.Items.Count - 1;
  ShowKind(ListSummary.ItemIndex);
end;

{ The summary starts right under the text when there is no warning. In a low window the summary gives up room, so the file list stays usable }
procedure TFormPreview.Resize;
var
  H, Gap: Integer;
begin
  inherited Resize;
  if (ListFiles = nil) or (ButtonCancel = nil) or (Parent = nil) then Exit;
  Gap := LabelFiles.Height + 8;
  if LabelWarning.Caption = '' then ListSummary.Top := LabelWarning.Top + 6
  else ListSummary.Top := LabelWarning.Top + LabelWarning.Height + 4;
  H := (CheckAlways.Top - ListSummary.Top - Gap) div 2;
  if H > MulDiv(180, PixelsPerInch, 96) then H := MulDiv(180, PixelsPerInch, 96);
  if H < 40 then Exit;
  ListSummary.Height := H;
  LabelFiles.Top := ListSummary.Top + H + 6;
  ListFiles.SetBounds(ListFiles.Left, ListSummary.Top + H + Gap + 2, ListFiles.Width,
    CheckAlways.Top - ListSummary.Top - H - Gap - 10);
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
  Item.Caption := KindShort[It.Kind];
  Item.SubItems.Add(It.Folder);
  if It.Kind = pkMove then Item.SubItems.Add(It.From + '  ->  ' + It.Rel) else Item.SubItems.Add(It.Rel);
  if It.Size < 0 then Item.SubItems.Add('') else Item.SubItems.Add(FormatSize(It.Size));
end;

end.
