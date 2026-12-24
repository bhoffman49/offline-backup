{ Checksums taken while robocopy copies (0.14). Included by OfflineEngine.pas.

  A copy used to read every file twice: robocopy to copy it, and afterwards the app for its checksums. Now workers read
  the files robocopy is about to copy, in its order and a little ahead of it: they leave the file in Windows' cache,
  where robocopy finds it. The PC's disks are nearly always quicker than the drive written to, so by the time the copy
  is done the checksums are too. Files robocopy got to first are left for the pass after the copy (HashCopied).

  A file's size and time are noted before and after it is read, and RecordChecksums compares them with the source and
  the copy once robocopy is done - a file that changed on the way is read again, never recorded with an old checksum. }

const
  EarlyThreads = 4;                    // the drive written to is the slow one; more would only fill the cache
  EarlyWindow = 1024 * 1024 * 1024;    // how far ahead of robocopy to read, at most

type
  TMemoryStatusEx_ = record
    dwLength, dwMemoryLoad: DWORD;
    TotalPhys, AvailPhys, TotalPage, AvailPage, TotalVirtual, AvailVirtual, AvailExtended: UInt64;
  end;

function GlobalMemoryStatusEx_(var M: TMemoryStatusEx_): BOOL; stdcall; external kernel32 name 'GlobalMemoryStatusEx';

threadvar
  EarlyItem: Integer;                  // the item this worker is on, and how much of it has been read
  EarlyRead: Int64;

constructor TEarlySums.Create(const SrcRoot: string; const Items: TPreviewItems);
var
  I, N: Integer;
  M: TMemoryStatusEx_;
  At: Int64;
  Threads: Integer;
begin
  inherited Create;
  FRoot := SrcRoot;
  SetLength(FRels, Length(Items));
  SetLength(FStart, Length(Items) + 1);
  N := 0;
  At := 0;
  for I := 0 to High(Items) do
    if Items[I].Kind in [pkAdd, pkUpdate] then
    begin
      FRels[N] := Items[I].Rel;
      FStart[N] := At;
      if Items[I].Size > 0 then Inc(At, Items[I].Size);
      Inc(N);
    end;
  FStart[N] := At;
  SetLength(FRels, N);
  SetLength(FFound, N);
  FillChar(M, SizeOf(M), 0);
  M.dwLength := SizeOf(M);
  FWindow := EarlyWindow;
  // not more than a quarter of the free memory, or the files would be out of the cache before robocopy gets there
  if GlobalMemoryStatusEx_(M) and (Int64(M.AvailPhys div 4) < FWindow) then FWindow := Int64(M.AvailPhys div 4);
  if N = 0 then Exit;
  Threads := HashThreadCount(SrcRoot);
  if Threads > EarlyThreads then Threads := EarlyThreads;
  FWork := TParallelWork.Create(N, Threads, ReadItem);
end;

destructor TEarlySums.Destroy;
begin
  FAbort := True;
  if FWork <> nil then FWork.Stop;
  FWork.Free;
  inherited Destroy;
end;

{ Holds a worker back while it is too far ahead of the copy }
procedure TEarlySums.Bytes(N: Int64);
begin
  Inc(EarlyRead, N);
  while not FAbort and not FCopyDone and (FStart[EarlyItem] + EarlyRead - FWritten > FWindow) do Sleep(20);
end;

procedure TEarlySums.ReadItem(Worker, Index: Integer);
var
  Path, Md5: string;
  Size, Time, Size2, Time2: Int64;
  Crc: Cardinal;
begin
  EarlyItem := Index;
  EarlyRead := 0;
  Bytes(0);
  // robocopy is past it (or done): reading it now would only get in its way
  if FAbort or FCopyDone or (FStart[Index + 1] < FWritten) then Exit;
  Path := FRoot + FRels[Index];
  if not FileStamp(Path, Size, Time) then Exit;
  if not FileSums(Path, False, Crc, Md5, Bytes, @FAbort) then Exit;
  if not FileStamp(Path, Size2, Time2) or (Size <> Size2) or (Time <> Time2) then Exit;
  FFound[Index] := CrcEntry(FRels[Index], Crc, Md5, Size, Time);
end;

procedure TEarlySums.Written(Total: Int64);
begin
  FWritten := Total;
end;

{ The copy has ended: no new files are begun. True once the ones being read are finished too }
function TEarlySums.Finish(Ms: DWORD): Boolean;
var
  I, N: Integer;
begin
  FCopyDone := True;
  Result := FWork = nil;
  if Result then Exit;
  FWork.Stop;
  if not FWork.WaitFor(Ms) then Exit;
  Result := True;
  FreeAndNil(FWork);
  N := 0;
  for I := 0 to High(FFound) do
    if FFound[I].Key <> '' then
    begin
      if N < I then FFound[N] := FFound[I];
      Inc(N);
    end;
  SetLength(FFound, N);
  SortCrcList(FFound, 0, N - 1);
end;

procedure TEarlySums.Abort;
begin
  FAbort := True;
end;

{ The checksums of a file, if it was read and still has this size and time }
function TEarlySums.Find(const Rel: string; Size, Time: Int64; out E: TCrcEntry): Boolean;
var
  I: Integer;
begin
  Result := False;
  if FWork <> nil then Exit;
  I := FindCrc(FFound, UpperCase(Rel));
  if (I < 0) or (FFound[I].Size <> Size) or (FFound[I].Time <> Time) then Exit;
  E := FFound[I];
  Result := True;
end;
