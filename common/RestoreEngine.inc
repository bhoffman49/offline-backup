{ Restore: putting files from an OFFLINE drive back on the PC. Included by OfflineEngine.pas.

  A restore point is a folder on the drive with <letter>-mirror\<name>\... in it: the drive's root (the newest copy)
  or a day's archive (ARCHIVE\MMDDYY: only what was replaced or deleted that day). Files and folders in it are named
  by their path below that folder ('C-mirror\Documents\letter.docx').

  Nothing in here writes to the OFFLINE drive. On the PC, a file is first copied under a temporary name next to its
  place and checked, and only then takes its place - so a cancelled or failed restore never leaves half a file. }

const
  RestoreTemp = '.offline-restore';

type
  // CopyFileExW's callback, declared here because Delphi and Free Pascal declare it differently
  TCopyFileProgress = function(TotalSize, Copied, StreamSize, StreamCopied: Int64; StreamNumber, Reason: DWORD;
    Source, Dest: THandle; Data: Pointer): DWORD; stdcall;

function CopyFileExW_(lpExisting, lpNew: PWideChar; lpProgress: TCopyFileProgress; lpData: Pointer; pbCancel: Pointer;
  dwFlags: DWORD): BOOL; stdcall; external kernel32 name 'CopyFileExW';

function RestorePoints(const Root: string): TRestorePoints;
var
  H: THandle;
  FD: TWin32FindDataW;
  Day: TDateTime;
  P: TRestorePoint;
  I: Integer;
begin
  SetLength(Result, 1);
  Result[0].Folder := '';
  Result[0].Day := 0;
  H := FindFirstFileW(PWideChar(WithSlash(Root) + ArchiveDir + '\*'), FD);
  if H = INVALID_HANDLE_VALUE then Exit;
  try
    repeat
      if (FD.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY = 0) or not IsArchiveName(FD.cFileName, Day) then Continue;
      P.Folder := ArchiveDir + '\' + FD.cFileName;
      P.Day := Day;
      SetLength(Result, Length(Result) + 1);
      I := High(Result);
      while (I > 1) and (Result[I - 1].Day < Day) do           // the newest day first
      begin
        Result[I] := Result[I - 1];
        Dec(I);
      end;
      Result[I] := P;
    until not FindNextFileW(H, FD);
  finally
    Windows.FindClose(H);
  end;
end;

function IsMirrorName(const S: string): Boolean;                // 'C-mirror'
begin
  Result := (Length(S) = 8) and CharInSet(UpCase(S[1]), ['A'..'Z']) and SameText(Copy(S, 2, 7), '-mirror');
end;

procedure SortDriveItems(var L: TDriveItems; Lo, Hi: Integer);

  function Compare(const A, B: TDriveItem): Integer;            // folders first, then by name
  begin
    if A.IsFolder <> B.IsFolder then
      if A.IsFolder then Exit(-1) else Exit(1);
    Result := CompareText(A.Name, B.Name);
    if Result = 0 then Result := CompareStr(A.Rel, B.Rel);
  end;

var
  I, J: Integer;
  Pivot, T: TDriveItem;
begin
  while Lo < Hi do
  begin
    Pivot := L[(Lo + Hi) div 2];
    I := Lo;
    J := Hi;
    repeat
      while Compare(L[I], Pivot) < 0 do Inc(I);
      while Compare(L[J], Pivot) > 0 do Dec(J);
      if I <= J then
      begin
        T := L[I];
        L[I] := L[J];
        L[J] := T;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    if J - Lo < Hi - I then
    begin
      SortDriveItems(L, Lo, J);
      Lo := I;
    end
    else
    begin
      SortDriveItems(L, I, Hi);
      Hi := J;
    end;
  end;
end;

{ What is in one folder of a restore point. Rel '' lists the backup folders themselves ('C-mirror\Documents'). The
  .md5 lists next to the backup folders are ours, not the user's, so they are left out; junctions too. }
function ListDriveFolder(const Root, Point, Rel: string): TDriveItems;
var
  N: Integer;

  procedure Scan(const Sub: string; Top: Boolean);
  var
    H: THandle;
    FD: TWin32FindDataW;
    Name, Base: string;
    Folder: Boolean;
  begin
    Base := WithSlash(Root);
    if Point <> '' then Base := Base + WithSlash(Point);
    H := FindFirstFileW(PWideChar(ExtendedPath(Base + Sub + '*')), FD);
    if H = INVALID_HANDLE_VALUE then Exit;
    try
      repeat
        Name := FD.cFileName;
        if (Name = '.') or (Name = '..') then Continue;
        Folder := FD.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY <> 0;
        if Folder and (FD.dwFileAttributes and FILE_ATTRIBUTE_REPARSE_POINT <> 0) then Continue;
        if Top then
        begin
          if Folder and IsMirrorName(Name) then Scan(Name + '\', False);
          Continue;
        end;
        if (Rel = '') and not Folder then Continue;
        if N = Length(Result) then SetLength(Result, N * 2 + 64);
        Result[N].Rel := Sub + Name;
        if Rel = '' then Result[N].Name := Sub + Name else Result[N].Name := Name;
        Result[N].IsFolder := Folder;
        if Folder then Result[N].Size := -1
        else Result[N].Size := Int64(FD.nFileSizeLow) or (Int64(FD.nFileSizeHigh) shl 32);
        Result[N].Time := Int64(FD.ftLastWriteTime.dwLowDateTime) or (Int64(FD.ftLastWriteTime.dwHighDateTime) shl 32);
        Inc(N);
      until not FindNextFileW(H, FD);
    finally
      Windows.FindClose(H);
    end;
  end;

begin
  Result := nil;
  N := 0;
  if Rel = '' then Scan('', True) else Scan(WithSlash(Rel), False);
  SetLength(Result, N);
  SortDriveItems(Result, 0, N - 1);
end;

{ 'C-mirror\Documents\sub\x' -> 'C-mirror\Documents' and 'sub\x' ('' for the backup folder itself) }
procedure SplitBackupPath(const Rel: string; out Folder, Inside: string);
var
  P: Integer;
begin
  Folder := Rel;
  Inside := '';
  P := System.Pos('\', Rel);
  if P = 0 then Exit;
  P := P + System.Pos('\', Copy(Rel, P + 1, MaxInt));
  if P = System.Pos('\', Rel) then Exit;
  Folder := Copy(Rel, 1, P - 1);
  Inside := Copy(Rel, P + 1, MaxInt);
end;

function OriginalPath(const Info: TDriveInfo; const Rel: string): string;
var
  Folder, Inside: string;
  I: Integer;
begin
  Result := '';
  SplitBackupPath(Rel, Folder, Inside);
  for I := 0 to High(Info.Sources) do
    if SameText(MirrorFolder(Info.Sources[I]), Folder) then
    begin
      Result := NormalizeSourcePath(Info.Sources[I].Path);
      if Inside <> '' then Result := WithSlash(Result) + Inside;
      Exit;
    end;
end;

{ Ticks: the files and folders chosen, a ticked folder standing for everything in it }

function TickIndex(const Ticks: TPathList; const Rel: string): Integer;
begin
  for Result := 0 to High(Ticks) do
    if SameText(Ticks[Result], Rel) then Exit;
  Result := -1;
end;

function IsInside(const Rel, Folder: string): Boolean;
begin
  Result := SameText(Copy(Rel, 1, Length(Folder) + 1), Folder + '\');
end;

function TickState(const Ticks: TPathList; const Rel: string): TTickState;
var
  I: Integer;
begin
  Result := tsOff;
  for I := 0 to High(Ticks) do
    if SameText(Ticks[I], Rel) or IsInside(Rel, Ticks[I]) then Exit(tsOn)
    else if IsInside(Ticks[I], Rel) then Result := tsSome;
end;

procedure SetTick(var Ticks: TPathList; const Root, Point, Rel: string; IsOn: Boolean);
var
  I, J, N: Integer;
  Folder: string;
  Items: TDriveItems;
begin
  if IsOn and (TickState(Ticks, Rel) = tsOn) then Exit;
  // a ticked folder above it stands for all its files: tick those one by one instead, down to this one
  if not IsOn then
    repeat
      Folder := '';
      for I := 0 to High(Ticks) do
        if IsInside(Rel, Ticks[I]) then
        begin
          Folder := Ticks[I];
          for J := I to High(Ticks) - 1 do Ticks[J] := Ticks[J + 1];
          SetLength(Ticks, High(Ticks));
          Break;
        end;
      if Folder = '' then Break;
      Items := ListDriveFolder(Root, Point, Folder);
      for I := 0 to High(Items) do AddPath(Ticks, Items[I].Rel);
    until False;
  // the item itself and whatever is ticked in it go ...
  N := 0;
  for I := 0 to High(Ticks) do
    if not SameText(Ticks[I], Rel) and not IsInside(Ticks[I], Rel) then
    begin
      Ticks[N] := Ticks[I];
      Inc(N);
    end;
  SetLength(Ticks, N);
  if IsOn then AddPath(Ticks, Rel);                             // ... and a tick covers all of it
end;

{ TDriveSearch }

constructor TDriveSearch.Create(const Root, Point, Text: string);
begin
  FRoot := Root;
  FPoint := Point;
  FText := UpperCase(Trim(Text));
  inherited Create(True);
end;

procedure TDriveSearch.Scan(const Rel: string);
var
  L: TDriveItems;
  I: Integer;
begin
  L := ListDriveFolder(FRoot, FPoint, Rel);
  for I := 0 to High(L) do
  begin
    if Terminated or Full then Exit;
    if (Rel <> '') and (System.Pos(FText, UpperCase(L[I].Name)) > 0) then
    begin
      SetLength(Found, Length(Found) + 1);
      Found[High(Found)] := L[I];
      Full := Length(Found) >= MaxFound;
    end;
    if L[I].IsFolder then Scan(L[I].Rel);
  end;
end;

procedure TDriveSearch.Execute;
begin
  if FText <> '' then Scan('');
end;

{ Restore itself }

type
  TRestoreFile = record
    Rel, Target: string;
    Size, Time: Int64;
    Kind: TPreviewKind;                                         // pkAdd, pkUpdate (another version is there) or pkSame
  end;

  TRestoreCopy = class                                          // what the callback of CopyFileExW needs
  public
    Owner: TOfflineCopy;
    Base: Int64;                                                // bytes of the files before this one
  end;

function RestoreProgress(TotalSize, Copied, StreamSize, StreamCopied: Int64; StreamNumber, Reason: DWORD;
  Source, Dest: THandle; Data: Pointer): DWORD; stdcall;
var
  C: TRestoreCopy;
begin
  C := TRestoreCopy(Data);
  Result := 0;                                                  // PROGRESS_CONTINUE
  if C.Owner.FCancelled then Exit(1);                           // PROGRESS_CANCEL: Windows removes the part copy
  C.Owner.FProgress.CurrentFileDone := Copied;
  C.Owner.FProgress.BytesCopied := C.Base + Copied;
  C.Owner.RestoreTick(False);
end;

procedure TOfflineCopy.RestoreTick(Always: Boolean);
begin
  if not Always and (GetTickCount - FLastReport < 200) then Exit;
  FLastReport := GetTickCount;
  if FCopyStarted > 0 then FProgress.Speed := Round(FProgress.BytesCopied / Seconds(FCopyStarted));
  Report;
end;

procedure MakeDirsLong(const Dir: string);
begin
  if (Length(Dir) <= 3) or IsDir(ExtendedPath(Dir)) then Exit;
  MakeDirsLong(ParentDir(Dir));
  CreateDirectoryW(PWideChar(ExtendedPath(Dir)), nil);
end;

{ Deletes a temporary file, a read-only one too }
procedure DropFile(const Path: string);
begin
  SetFileAttributesW(PWideChar(ExtendedPath(Path)), FILE_ATTRIBUTE_NORMAL);
  DeleteFileW(PWideChar(ExtendedPath(Path)));
end;

{ The volume label of the drive a path is on, '' if it has none }
function LabelOf(const Path: string): string;
var
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  FillChar(Buf, SizeOf(Buf), 0);
  if (Copy(Path, 2, 2) = ':\') and
    GetVolumeInformationW_(PWideChar(Copy(Path, 1, 3)), Buf, MAX_PATH, nil, nil, nil, nil, 0) then
    Result := PWideChar(@Buf[0]);
end;

function RestoreTargetProblem(const DriveRoot, Folder: string): string;
begin
  Result := '';
  if IsOfflineLabel(LabelOf(Folder)) or SameText(Copy(WithSlash(Folder), 1, Length(DriveRoot)), DriveRoot) then
    Result := 'That folder is on an OFFLINE drive. Files are restored to the PC, never to a backup drive.'
  else if not IsDir(ExtendedPath(Folder)) then Result := Folder + ' is not there.';
end;

function TOfflineCopy.Restore(const Job: TRestoreJob): TCopyResult;
var
  Files: array of TRestoreFile;
  N: Integer;
  Dirs: TPathList;
  Base: string;
  KeepLetters: Boolean;

  function TargetOf(const Rel: string): string;
  begin
    if Job.TargetFolder = '' then Result := OriginalPath(FInfo, Rel)
    else if KeepLetters then Result := WithSlash(Job.TargetFolder) + Rel
    else Result := WithSlash(Job.TargetFolder) + Copy(Rel, System.Pos('\', Rel) + 1, MaxInt);
  end;

  procedure AddFile(const Rel: string; Size, Time: Int64);
  var
    S, T: Int64;
  begin
    if N = Length(Files) then SetLength(Files, N * 2 + 256);
    Files[N].Rel := Rel;
    Files[N].Target := TargetOf(Rel);
    Files[N].Size := Size;
    Files[N].Time := Time;
    if not FileStamp(Files[N].Target, S, T) then Files[N].Kind := pkAdd
    else if (S = Size) and SameFileTime(T, Time) then Files[N].Kind := pkSame
    else Files[N].Kind := pkUpdate;
    Inc(N);
  end;

  procedure AddTree(const Rel: string);
  var
    L: TDriveItems;
    I: Integer;
  begin
    if FCancelled then Exit;
    AddPath(Dirs, TargetOf(Rel));
    L := ListDriveFolder(FDrive, Job.Point, Rel);
    for I := 0 to High(L) do
      if L[I].IsFolder then AddTree(L[I].Rel) else AddFile(L[I].Rel, L[I].Size, L[I].Time);
    FProgress.Status := 'Looking at what is on the PC ... ' + FormatFloat('#,##0', N) + ' files';
    RestoreTick(False);
  end;

  { CRC32 of a file, giving up when the run is cancelled }
  function CrcOf(const Path: string; out Crc: Cardinal): Boolean;
  var
    H: THandle;
    Buf: array of Byte;
    Got: DWORD;
    Hasher: THasher;
    D: TDigest;
  begin
    Result := False;
    Crc := 0;
    H := CreateFileW(PWideChar(ExtendedPath(Path)), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING,
      FILE_FLAG_SEQUENTIAL_SCAN, 0);
    if H = INVALID_HANDLE_VALUE then Exit;
    Hasher := NewHasher(haCRC32);
    try
      SetLength(Buf, 1024 * 1024);
      repeat
        if FCancelled or not Windows.ReadFile(H, Buf[0], Length(Buf), Got, nil) then Exit;
        if Got > 0 then Hasher.Update(@Buf[0], Got);
      until Got = 0;
      Hasher.Final(D);
      Crc := Cardinal(StrToInt64('$' + DigestToHex(D)));
      Result := True;
    finally
      Hasher.Free;
      CloseHandle(H);
    end;
  end;

var
  Preview: TCopyPreview;
  GoAhead, Known: Boolean;
  Crcs: TCrcList;
  CrcFolder, Folder, Inside, Temp, Source, Problem, S: string;
  I, J, K, Verified, Unchecked, Existing, Same: Integer;
  Size, Time: Int64;
  Attr: DWORD;
  Crc: Cardinal;
  Copier: TRestoreCopy;
  Need: array['A'..'Z'] of Int64;
  Avail, TotalBytes, TotalFree: UInt64;
  C: Char;
begin
  Result := crFailed;
  RestoreReplace := False;
  if not CheckTarget then Exit;
  try
    FProgress := Default(TCopyProgress);
    FProgress.Restoring := True;
    FProgress.Speed := -1;
    FProgress.Status := 'Looking at what is on the PC ...';
    FCopyStarted := 0;
    Report;
    ReadDriveInfo(FDrive, FInfo);
    Base := FDrive;
    if Job.Point <> '' then Base := Base + Job.Point + '\';
    if Job.TargetFolder <> '' then
    begin
      Problem := RestoreTargetProblem(FDrive, Job.TargetFolder);
      if Problem <> '' then
      begin
        SkipReason := Copy(Problem, 1, Length(Problem) - 1);
        Log(DriveTag + ': ' + Problem);
        Exit(crSkipped);
      end;
    end;
    // D-mirror\MUSIC and E-mirror\MUSIC would both become MUSIC: then the letter folders are kept
    KeepLetters := False;
    for I := 0 to High(Job.Rels) do
      for J := 0 to I - 1 do
      begin
        SplitBackupPath(Job.Rels[I], Folder, S);
        SplitBackupPath(Job.Rels[J], Inside, S);
        if not SameText(Folder, Inside) and SameText(Copy(Folder, 10, MaxInt), Copy(Inside, 10, MaxInt)) then
          KeepLetters := True;
      end;
    // back to where they came from: the place has to be known, on this PC, and not an OFFLINE drive
    if Job.TargetFolder = '' then
      for I := 0 to High(Job.Rels) do
      begin
        SplitBackupPath(Job.Rels[I], Folder, Inside);
        S := OriginalPath(FInfo, Folder);
        Problem := '';
        if S = '' then Problem := 'the drive no longer says where ' + Folder + ' came from'
        else if not IsDir(Copy(S, 1, 3)) then Problem := 'there is no drive ' + Copy(S, 1, 2) + ' on this PC for ' + Folder
        else if IsOfflineLabel(LabelOf(S)) then Problem := S + ' is on an OFFLINE drive';
        if Problem = '' then Continue;
        SkipReason := Problem + ' - restore to another folder instead';
        Log(DriveTag + ': ' + SkipReason);
        Exit(crSkipped);
      end;

    N := 0;
    Dirs := nil;
    for I := 0 to High(Job.Rels) do
    begin
      if FCancelled then Break;
      if IsDir(ExtendedPath(Base + Job.Rels[I])) then AddTree(Job.Rels[I])
      else if FileStamp(Base + Job.Rels[I], Size, Time) then AddFile(Job.Rels[I], Size, Time);
    end;
    SetLength(Files, N);
    if FCancelled then Exit(crCancelled);

    Preview := Default(TCopyPreview);
    Preview.Drive := DriveTag;
    Preview.Restore := True;
    Preview.Target := Job.TargetFolder;
    SetLength(Preview.Items, N);
    Existing := 0;
    Same := 0;
    for I := 0 to N - 1 do
    begin
      SplitBackupPath(Files[I].Rel, Folder, Inside);
      Preview.Items[I].Kind := Files[I].Kind;
      Preview.Items[I].Folder := Copy(Folder, 10, MaxInt);
      Preview.Items[I].Rel := Files[I].Target;
      Preview.Items[I].Size := Files[I].Size;
      if Files[I].Kind = pkSame then Inc(Same);
      if Files[I].Kind = pkUpdate then
      begin
        Inc(Existing);
        FileStamp(Files[I].Target, Size, Time);
        if Time > Files[I].Time then Preview.Items[I].From := 'newer'
        else Preview.Items[I].From := 'older';
      end;
    end;
    if Job.Point = '' then S := 'the newest copy' else S := Job.Point;
    Log(Format('%s: restoring from %s: %d new, %d there in another version, %d the same already', [DriveTag, S,
      N - Existing - Same, Existing, Same]));
    GoAhead := True;
    if Assigned(FOnPreview) then
    begin
      FProgress.Status := 'Waiting for you - click Restore or Cancel';
      Report;
      GoAhead := False;
      FOnPreview(Preview, GoAhead);
    end;
    if not GoAhead or FCancelled then
    begin
      Log(DriveTag + ': restore cancelled at the preview - nothing changed on the PC');
      Exit(crStopped);
    end;

    // is there room? (a replaced file needs its room too: the old one goes only once the new one is there)
    for C := 'A' to 'Z' do Need[C] := 0;
    for I := 0 to N - 1 do
      if (Files[I].Kind = pkAdd) or (Files[I].Kind = pkUpdate) and RestoreReplace then
      begin
        Inc(FProgress.FilesTotal);
        Inc(FProgress.BytesTotal, Files[I].Size);
        if CharInSet(UpCase(Files[I].Target[1]), ['A'..'Z']) then
          Inc(Need[UpCase(Files[I].Target[1])], Files[I].Size);
      end;
    for C := 'A' to 'Z' do
      if (Need[C] > 0) and GetDiskFreeSpaceExW_(PWideChar(string(C) + ':\'), Avail, TotalBytes, TotalFree) and
        (UInt64(Need[C]) > Avail) then
      begin
        SkipReason := 'not enough room on ' + C + ': - ' + FormatSize(Need[C]) + ' needed, ' + FormatSize(Avail) +
          ' free. Nothing was restored';
        Log(DriveTag + ': ' + SkipReason);
        Exit(crSkipped);
      end;

    for I := 0 to High(Dirs) do MakeDirsLong(Dirs[I]);
    FCopyStarted := Now;
    FLastReport := 0;
    FProgress.Status := 'Restoring from ' + DriveTag;
    FProgress.Folder := FLabel;                                 // the window shows the counts lines once Folder is set
    CrcFolder := '';
    Crcs := nil;
    Verified := 0;
    Unchecked := 0;
    Copier := TRestoreCopy.Create;
    try
      Copier.Owner := Self;
      for I := 0 to N - 1 do
      begin
        if FCancelled then Break;
        if not ((Files[I].Kind = pkAdd) or (Files[I].Kind = pkUpdate) and RestoreReplace) then Continue;
        SplitBackupPath(Files[I].Rel, Folder, Inside);
        // checksums are kept for the newest copy, not for the archives
        if (Job.Point = '') and not SameText(Folder, CrcFolder) then
        begin
          Crcs := LoadCrcList(FDrive + ChecksumDir + '\' + Folder + '.crc');
          CrcFolder := Folder;
        end;
        Source := Base + Files[I].Rel;
        Temp := Files[I].Target + RestoreTemp;
        FProgress.CurrentFile := Files[I].Rel;
        FProgress.CurrentFileSize := Files[I].Size;
        FProgress.CurrentFileDone := 0;
        Copier.Base := FProgress.BytesCopied;
        RestoreTick(False);
        MakeDirsLong(ParentDir(Files[I].Target));
        Problem := '';
        Known := False;
        if not CopyFileExW_(PWideChar(ExtendedPath(Source)), PWideChar(ExtendedPath(Temp)), RestoreProgress, Copier,
          nil, 0) then
          Problem := 'could not be copied (' + SysErrorMessage(GetLastError) + ')';
        if FCancelled then
        begin
          DropFile(Temp);
          Break;
        end;
        if Problem = '' then
        begin
          K := -1;
          if Job.Point = '' then K := FindCrc(Crcs, UpperCase(Inside));
          Known := (K >= 0) and (Crcs[K].Size = Files[I].Size) and SameFileTime(Crcs[K].Time, Files[I].Time);
          if Known then
            if not CrcOf(Temp, Crc) then
            begin
              if FCancelled then
              begin
                DropFile(Temp);
                Break;
              end;
              Problem := 'could not be read back';
            end
            else if Crc <> Crcs[K].Crc then
              Problem := 'does not match its checksum - the file on the OFFLINE drive is damaged, not restored';
        end;
        if Problem = '' then
        begin
          // a read-only file can't be replaced; the restored file brings its own attributes
          Attr := GetFileAttributesW(PWideChar(ExtendedPath(Files[I].Target)));
          if (Attr <> INVALID_FILE_ATTRIBUTES) and (Attr and FILE_ATTRIBUTE_READONLY <> 0) and
            (Files[I].Kind = pkUpdate) then
            SetFileAttributesW(PWideChar(ExtendedPath(Files[I].Target)), Attr and not FILE_ATTRIBUTE_READONLY);
          // for a new file no "replace": one that turned up there since the preview is left alone
          J := 0;
          if Files[I].Kind = pkUpdate then J := MOVEFILE_REPLACE_EXISTING;
          if not MoveFileExW(PWideChar(ExtendedPath(Temp)), PWideChar(ExtendedPath(Files[I].Target)), J) then
          begin
            Problem := 'could not take its place (' + SysErrorMessage(GetLastError) + ')';
            if (Attr <> INVALID_FILE_ATTRIBUTES) and (Files[I].Kind = pkUpdate) then
              SetFileAttributesW(PWideChar(ExtendedPath(Files[I].Target)), Attr);
          end;
        end;
        FProgress.BytesCopied := Copier.Base + Files[I].Size;
        if Problem <> '' then
        begin
          DropFile(Temp);
          Inc(FProgress.Errors);
          Inc(FProgress.ErrorBytes, Files[I].Size);
          Log('  ' + Files[I].Rel + ': ' + Problem);
          Continue;
        end;
        if Known then Inc(Verified) else Inc(Unchecked);
        Inc(FProgress.FilesDone);
        Inc(FProgress.FilesDoneBytes, Files[I].Size);
      end;
    finally
      Copier.Free;
    end;
    FProgress.CurrentFile := '';
    RestoreChecked := Verified;
    RestoreTick(True);
    if Job.TargetFolder = '' then S := 'the original place' else S := Job.TargetFolder;
    Log(Format('%s: %d file(s), %s restored to %s; %d checked against their checksum, %d without one, %d failed',
      [DriveTag, FProgress.FilesDone, FormatSize(FProgress.FilesDoneBytes), S, Verified, Unchecked, FProgress.Errors]));
    if FCancelled then
    begin
      Log(DriveTag + ': restore cancelled - the files restored so far stay');
      Exit(crCancelled);
    end;
    if FProgress.Errors = 0 then Result := crOk;
  except
    on E: Exception do
    begin
      Log('FAILED: ' + E.Message);
      Result := crFailed;
    end;
  end;
end;
