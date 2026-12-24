{ Tests for Restore (0.14): restore points, listing, ticks, search, the preview, and putting files back. Included by
  EngineTest.dpr (uses its Check, Work, H and the file helpers). A folder stands in for the OFFLINE drive. }

var
  RestoreGo, RestoreRepl: Boolean;
  RestoreEngine_: TOfflineCopy;

type
  TRestoreHandler = class
    procedure Preview(const P: TCopyPreview; var GoAhead: Boolean);
    procedure CancelAt(const P: TCopyProgress);
  end;

procedure TRestoreHandler.Preview(const P: TCopyPreview; var GoAhead: Boolean);
begin
  H.LastPreview := P;
  Inc(H.Previews);
  RestoreEngine_.RestoreReplace := RestoreRepl;
  GoAhead := RestoreGo;
end;

procedure TRestoreHandler.CancelAt(const P: TCopyProgress);
begin
  if P.CurrentFile <> '' then RestoreEngine_.Cancel;
end;

function RunRestore(const S: TBackupSettings; const D, Point, Target: string; const Rels: array of string;
  out Checked: Integer; CancelInside: Boolean = False): TCopyResult;
var
  Job: TRestoreJob;
  I: Integer;
  RH: TRestoreHandler;
begin
  Job.Point := Point;
  Job.TargetFolder := Target;
  SetLength(Job.Rels, Length(Rels));
  for I := 0 to High(Rels) do Job.Rels[I] := Rels[I];
  RH := TRestoreHandler.Create;
  RestoreEngine_ := TOfflineCopy.Create(S, D, 'OFFLINE-T');
  try
    RestoreEngine_.AllowFolderTarget := True;
    RestoreEngine_.OnLog := H.Log;
    RestoreEngine_.OnProgress := H.Progress;
    if CancelInside then RestoreEngine_.OnProgress := RH.CancelAt;
    RestoreEngine_.OnPreview := RH.Preview;
    Result := RestoreEngine_.Restore(Job);
    Checked := RestoreEngine_.RestoreChecked;
  finally
    RestoreEngine_.Free;
    RH.Free;
  end;
end;

{ Every file and folder of a tree with its size and time, to see whether anything changed }
function TreeText(const Dir: string): string;
var
  FD: TWin32FindDataW;
  F: THandle;
  Name: string;
begin
  Result := '';
  F := FindFirstFileW(PWideChar(Dir + '*'), FD);
  if F = INVALID_HANDLE_VALUE then Exit;
  repeat
    Name := FD.cFileName;
    if (Name = '.') or (Name = '..') then Continue;
    Result := Result + Dir + Name + ' ' + IntToStr(FD.nFileSizeLow) + ' ' + IntToStr(FD.ftLastWriteTime.dwLowDateTime) + #10;
    if FD.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then Result := Result + TreeText(Dir + Name + '\');
  until not FindNextFileW(F, FD);
  Windows.FindClose(F);
end;

procedure TestRestore;
var
  S: TBackupSettings;
  Info: TDriveInfo;
  D, Src, M, Target, Before, LongDir: string;
  R: TCopyResult;
  Points: TRestorePoints;
  L: TDriveItems;
  T: TPathList;
  Find: TDriveSearch;
  I, Checked: Integer;
  F: THandle;
begin
  WriteLn('--- restore');
  D := Work + 'FAKEDRIVE9\';
  Src := Work + 'rest\Docs';
  M := SourceLetter(Work) + '-mirror\Docs';
  Target := Work + 'rest-out';
  WriteFile(Src + '\a.txt', 'a one');
  WriteFile(Src + '\b.txt', 'b one');
  WriteFile(Src + '\ro.txt', 'read only, one');
  WriteFile(Src + '\sub\c.txt', 'c one');
  WriteFile(Src + '\sub\deep\d.txt', 'd one');
  WriteFileW(Src + '\' + Uni, 'unicode');
  WriteFileW(Src + '\big.bin', StringOfChar(AnsiChar('x'), 6000000));
  ForceDirectories(Src + '\empty');
  ForceDirectories(Target);
  S := Settings;
  S.Sources := nil;
  S.Exclude := nil;
  S.PreviewAlways := False;
  S.RecordChecksums := True;
  ForceDirectories(D);
  Info := NewDriveInfo('OFFLINE-T', 'restore test');
  Info.HasList := True;
  SetLength(Info.Sources, 1);
  Info.Sources[0].Path := Src;
  Info.Sources[0].Name := 'Docs';
  Info.Sources[0].Enabled := True;
  WriteDriveInfo(D, Info);
  H.PreviewAnswer := True;
  Check(RunWithPreview(S, D) = crOk, 'a first copy to restore from');
  WriteFile(Src + '\a.txt', 'a, second edition');
  DeleteFile(Src + '\b.txt');
  Check(RunWithPreview(S, D) = crOk, 'a second copy, so there is an archive');
  Before := TreeText(D);

  Points := RestorePoints(D);
  Check((Length(Points) = 2) and (Points[0].Folder = '') and (Points[1].Folder = ArchiveFolderName(Now)),
    'two restore points: the newest copy and today''s archive');
  L := ListDriveFolder(D, '', '');
  Check((Length(L) = 1) and (L[0].Rel = M) and L[0].IsFolder, 'the top lists the backup folders, not their .md5 files');
  L := ListDriveFolder(D, '', M);
  Check((Length(L) = 6) and L[0].IsFolder and L[1].IsFolder and (L[2].Name = 'a.txt'), 'a folder''s contents, folders first (' +
    IntToStr(Length(L)) + ')');
  L := ListDriveFolder(D, Points[1].Folder, M);
  Check((Length(L) = 2) and (L[0].Name = 'a.txt') and (L[1].Name = 'b.txt'), 'the archive holds only what changed');
  ReadDriveInfo(D, Info);
  Check(OriginalPath(Info, M + '\sub\c.txt') = Src + '\sub\c.txt', 'where a file came from');
  Check(OriginalPath(Info, 'Z-mirror\Other\x') = '', '... not known for a folder that is not on the list');

  // ticks
  T := nil;
  SetTick(T, D, '', M, True);
  Check((TickState(T, M) = tsOn) and (TickState(T, M + '\sub\c.txt') = tsOn), 'a ticked folder covers what is in it');
  SetTick(T, D, '', M + '\sub\c.txt', False);
  Check((TickState(T, M) = tsSome) and (TickState(T, M + '\sub') = tsSome) and (TickState(T, M + '\sub\c.txt') = tsOff) and
    (TickState(T, M + '\sub\deep\d.txt') = tsOn) and (TickState(T, M + '\a.txt') = tsOn), 'one file in it unticked');
  SetTick(T, D, '', M, True);
  Check((Length(T) = 1) and (T[0] = M), 'ticking the folder again covers it all');
  SetTick(T, D, '', M, False);
  Check(Length(T) = 0, 'and unticking it leaves nothing');

  // search
  Find := TDriveSearch.Create(D, '', 'D.TX');
  Find.Start;
  Find.WaitFor;
  Check((Length(Find.Found) = 1) and (Find.Found[0].Rel = M + '\sub\deep\d.txt'), 'search finds a file by part of its name');
  Find.Free;

  // to another folder
  RestoreGo := False;
  RestoreRepl := False;
  R := RunRestore(S, D, '', Target, [M], Checked);
  Check((R = crStopped) and (TreeText(Target + '\') = ''), 'cancelled at the preview: nothing written');
  RestoreGo := True;
  R := RunRestore(S, D, '', Target, [M], Checked);
  Check((R = crOk) and (ReadFile(Target + '\Docs\a.txt') = 'a, second edition') and
    (ReadFile(Target + '\Docs\sub\deep\d.txt') = 'd one'), 'a whole folder restored to another place');
  Check((FileSizeW(Target + '\Docs\' + Uni) = 7) and (FileSizeW(Target + '\Docs\big.bin') = 6000000) and
    DirectoryExists(Target + '\Docs\empty'), '... with non-ANSI names, big files and empty folders');
  Check(Checked = 6, '... each checked against its checksum (' + IntToStr(Checked) + ' of 6)');
  Check((H.Last.FilesDone = 6) and (H.Last.Errors = 0) and (H.Last.Percent = 100), '... and counted');
  Check(FileAge(Target + '\Docs\a.txt') = FileAge(Src + '\a.txt'), '... with its own date');
  R := RunRestore(S, D, '', Target, [M], Checked);
  Check((R = crOk) and (PreviewCount(pkSame) = 6) and (H.Last.FilesDone = 0), 'again: all the same, nothing to do');

  // a different version is there
  WriteFile(Target + '\Docs\a.txt', 'changed on the PC meanwhile');
  R := RunRestore(S, D, '', Target, [M + '\a.txt', M + '\ro.txt'], Checked);
  Check((R = crOk) and (PreviewCount(pkUpdate) = 1) and (ReadFile(Target + '\Docs\a.txt') = 'changed on the PC meanwhile'),
    'a file that differs is left alone');
  FileSetAttr(Target + '\Docs\a.txt', 1);
  RestoreRepl := True;
  R := RunRestore(S, D, '', Target, [M + '\a.txt'], Checked);
  Check((R = crOk) and (ReadFile(Target + '\Docs\a.txt') = 'a, second edition'), '... unless the preview says to replace it (read-only too)');
  RestoreRepl := False;

  // the archive, to the original place
  R := RunRestore(S, D, Points[1].Folder, '', [M + '\b.txt'], Checked);
  Check((R = crOk) and (ReadFile(Src + '\b.txt') = 'b one') and (Checked = 0), 'a deleted file back from the archive to its own place');
  R := RunRestore(S, D, Points[1].Folder, '', [M + '\a.txt'], Checked);
  Check((R = crOk) and (ReadFile(Src + '\a.txt') = 'a, second edition'), 'the newer file on the PC is kept');

  // long paths
  LongDir := Target + '\' + StringOfChar('l', 120) + '\' + StringOfChar('m', 110);
  ForceDirectories(Target + '\' + StringOfChar('l', 120));
  CreateDirectoryW(PWideChar('\\?\' + LongDir), nil);
  R := RunRestore(S, D, '', LongDir, [M + '\sub'], Checked);
  Check((R = crOk) and (GetFileAttributesW(PWideChar('\\?\' + LongDir + '\Docs\sub\deep\d.txt')) <> $FFFFFFFF),
    'to a path longer than 260 characters');

  // cancel in the middle of a file
  R := RunRestore(S, D, '', Target + '\Docs\empty', [M + '\big.bin'], Checked, True);
  Check((R = crCancelled) and (Pos('big.bin', TreeText(Target + '\Docs\empty\')) = 0), 'cancelled inside a file: no part of it is left');

  // refused places
  R := RunRestore(S, D, '', D + 'x', [M], Checked);
  Check(R = crSkipped, 'never to the backup drive itself');
  R := RunRestore(S, D, '', Work + 'not there', [M], Checked);
  Check(R = crSkipped, 'not to a folder that is not there');
  Info.Sources[0].Path := 'B:\Docs';
  Check(RestoreTargetProblem(D, Target) = '', 'an ordinary folder is fine');

  Check(TreeText(D) = Before, 'nothing on the drive was changed by any of this');

  // a damaged file on the drive: same size and date, other content
  I := FileAge(D + M + '\sub\c.txt');
  WriteFile(D + M + '\sub\c.txt', 'c 0ne');
  FileSetDate(D + M + '\sub\c.txt', I);
  F := CreateFileW(PWideChar(D + M + '\a.txt'), GENERIC_READ, 0, nil, OPEN_EXISTING, 0, 0);     // and one that is locked
  R := RunRestore(S, D, '', Target + '\Docs\empty', [M + '\sub\c.txt', M + '\a.txt', M + '\ro.txt'], Checked);
  CloseHandle(F);
  Check((R = crFailed) and (H.Last.Errors = 2) and (H.Last.FilesDone = 1), 'damaged and locked files fail, the others go on');
  Check((Pos('damaged', H.LogText) > 0) and not FileExists(Target + '\Docs\empty\Docs\sub\c.txt') and
    (Pos('.offline-restore', TreeText(Target + '\')) = 0), '... the damaged one is not restored, no temporary files left');
end;

{ Verify drive notices files that are gone from the drive, and a copy clears it up }
{ A file of this size without writing it }
procedure BigFile(const Path: string; Size: Int64);
var
  F: THandle;
  Hi: LongInt;
begin
  F := CreateFileW(PWideChar(Path), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, 0, 0);
  Hi := LongInt(Size shr 32);
  SetFilePointer(F, LongInt(Size and $FFFFFFFF), @Hi, FILE_BEGIN);
  SetEndOfFile(F);
  CloseHandle(F);
end;

procedure TestMissing;
var
  S: TBackupSettings;
  Info: TDriveInfo;
  D, Src, M: string;
  R: TCopyResult;
begin
  WriteLn('--- files missing from the drive');
  D := Work + 'FAKEDRIVE10\';
  Src := Work + 'miss\Docs';
  M := D + SourceLetter(Work) + '-mirror\Docs\';
  WriteFile(Src + '\a.txt', 'a');
  WriteFile(Src + '\b.txt', 'b');
  WriteFile(Src + '\sub\c.txt', 'c');
  S := Settings;
  S.Sources := nil;
  S.Exclude := nil;
  S.RecordChecksums := True;
  ForceDirectories(D);
  Info := NewDriveInfo('OFFLINE-T', 'missing test');
  Info.HasList := True;
  SetLength(Info.Sources, 1);
  Info.Sources[0].Path := Src;
  Info.Sources[0].Name := 'Docs';
  Info.Sources[0].Enabled := True;
  WriteDriveInfo(D, Info);
  Check(RunVerifyOn(D) = crSkipped, 'nothing copied yet: nothing to verify, not "ok"');
  H.PreviewAnswer := True;
  Check((RunWithPreview(S, D) = crOk) and (RunVerifyOn(D) = crOk) and (H.Last.Missing = 0), 'copied and verified');
  DeleteFile(M + 'b.txt');
  H.LogText := '';
  R := RunVerifyOn(D);
  Check((R = crFailed) and (H.Last.Missing = 1) and (H.Last.Errors = 0) and (Pos('MISSING: ', H.LogText) > 0) and
    (LastRun(D).Result = 'verify: 1 missing'), 'one deleted file is found (' + LastRun(D).Result + ')');
  R := RunVerifyOn(D);
  Check((R = crFailed) and (H.Last.Missing = 1), '... and the next time too');
  Check((RunWithPreview(S, D) = crOk) and FileExists(M + 'b.txt') and (RunVerifyOn(D) = crOk), 'a copy puts it back');
  DeleteFile(M + 'b.txt');
  DeleteFile(Src + '\b.txt');
  Check((RunVerifyOn(D) = crFailed) and (RunWithPreview(S, D) = crOk) and (RunVerifyOn(D) = crOk),
    'gone from the PC as well: forgotten at the next copy');
  // a file deleted on the PC: counted as moved to the archive, so the end of the run does not say "up to date"
  WriteFile(Src + '\d.txt', 'd');
  Check((RunWithPreview(S, D) = crOk) and (H.Last.Deleted = 0), 'nothing deleted');
  DeleteFile(Src + '\d.txt');
  Check((RunWithPreview(S, D) = crOk) and (H.Last.Deleted = 1) and H.Last.DeletedKept and (H.Last.FilesDone = 0),
    'a file gone from the PC is counted as archived');
  // a FAT32 drive and a file of 4 GB (only as big as that on paper; nothing is copied)
  Check((DriveFileSystem('C:\') = 'NTFS') and (Fat32Note('C:\') = ''), 'NTFS drive: no note');
  FileSystemOverride := 'FAT32';
  Check(Fat32Note(D) <> '', 'FAT32 drive: a note');
  H.LogText := '';
  Check((RunWithPreview(S, D) = crOk) and (Pos('too big', H.LogText) = 0), 'FAT32: small files are fine');
  BigFile(Src + '\big.bin', Int64($FFFFFFFF) + 1);
  H.PreviewAnswer := False;
  H.LogText := '';
  R := RunWithPreview(S, D);
  Check((R = crStopped) and (Pos('1 file(s) are too big for this drive and cannot be copied: Docs\big.bin.', H.LogText) > 0),
    'FAT32: a file of 4 GB is named before the copy');
  BigFile(Src + '\big.bin', $FFFFFFFF);
  H.LogText := '';
  R := RunWithPreview(S, D);
  Check((R = crStopped) and (Pos('too big', H.LogText) = 0), 'FAT32: one byte less fits');
  FileSystemOverride := '';
  BigFile(Src + '\big.bin', Int64($FFFFFFFF) + 1);
  R := RunWithPreview(S, D);
  Check((R = crStopped) and (Pos('too big', H.LogText) = 0), 'NTFS: no limit');
  H.PreviewAnswer := True;
  DeleteFile(Src + '\big.bin');
  // the whole mirror gone, only the checksum list left
  DeleteFile(M + 'a.txt');
  DeleteFile(M + 'sub\c.txt');
  RemoveDir(M + 'sub');
  RemoveDir(M);
  DeleteFile(D + SourceLetter(Work) + '-mirror\Docs.md5');
  RemoveDir(D + SourceLetter(Work) + '-mirror');
  R := RunVerifyOn(D);
  Check(H.Last.Percent = 0, 'nothing on the drive to read: the bar stays empty');
  Check((R = crFailed) and (H.Last.Missing = 2) and (H.Last.FilesTotal = 0), 'everything deleted: all of it is missing');
  Check((RunWithPreview(S, D) = crOk) and FileExists(M + 'sub\c.txt') and (RunVerifyOn(D) = crOk), '... and copied again');
end;
