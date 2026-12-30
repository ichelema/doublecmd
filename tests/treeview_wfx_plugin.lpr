{
  Test WFX plugin for tests/treeview_wfx_regression.lpr.

  Lists the local directory "wfxroot", next to the DefaultIniName that
  Double Commander passes to FsSetDefaultParams (gpCfgDir + 'wfx.ini'),
  as the plugin file system. The tree view can then be exercised on a
  TWfxPluginFileSource, the file source of SFTP via the FTP plugin,
  without a network connection. Listing only: no file operations.
  A directory named "slow" takes SlowDelay milliseconds to list.

  Build from the repository root:

    fpc -Fusdk -Fisdk -FU<out> -o<out>/treeview_wfx.wfx tests/treeview_wfx_plugin.lpr
}
library treeview_wfx_plugin;

{$mode objfpc}{$H+}
{$include calling.inc}

uses
  SysUtils, WfxPlugin;

const
  SlowDelay = 700;

type
  PSearchRec = ^TSearchRec;

var
  Root: String = '';

procedure FillFindData(const Rec: TSearchRec; var FindData: TWin32FindData);
begin
  FillChar(FindData, SizeOf(FindData), 0);
  if (Rec.Attr and faDirectory) <> 0 then
    FindData.dwFileAttributes := FILE_ATTRIBUTE_DIRECTORY
  else
  begin
    FindData.dwFileAttributes := FILE_ATTRIBUTE_NORMAL;
    FindData.nFileSizeLow := DWORD(Rec.Size);
  end;
  // Unknown modification time
  FindData.ftLastWriteTime.dwHighDateTime := $FFFFFFFF;
  FindData.ftLastWriteTime.dwLowDateTime := $FFFFFFFE;
  StrPLCopy(FindData.cFileName, Rec.Name, High(FindData.cFileName));
end;

function FsInit(PluginNr: Integer; pProgressProc: TProgressProc;
  pLogProc: TLogProc; pRequestProc: TRequestProc): Integer; dcpcall;
begin
  Result := 0;
end;

procedure FsSetDefaultParams(dps: pFsDefaultParamStruct); dcpcall;
begin
  Root := ExtractFilePath(StrPas(dps^.DefaultIniName)) + 'wfxroot';
end;

function FsFindFirst(Path: PAnsiChar; var FindData: TWin32FindData): THandle; dcpcall;
var
  Search: PSearchRec;
begin
  Result := wfxInvalidHandle;
  if Root = '' then Exit;
  if ExtractFileName(ExcludeTrailingPathDelimiter(StrPas(Path))) = 'slow' then
    Sleep(SlowDelay);
  New(Search);
  if FindFirst(Root + IncludeTrailingPathDelimiter(StrPas(Path)) + '*',
               faAnyFile, Search^) = 0 then
  begin
    FillFindData(Search^, FindData);
    Result := THandle(Search);
  end
  else
  begin
    FindClose(Search^);
    Dispose(Search);
  end;
end;

function FsFindNext(Hdl: THandle; var FindData: TWin32FindData): BOOL; dcpcall;
var
  Search: PSearchRec absolute Hdl;
begin
  Result := FindNext(Search^) = 0;
  if Result then
    FillFindData(Search^, FindData);
end;

function FsFindClose(Hdl: THandle): Integer; dcpcall;
var
  Search: PSearchRec absolute Hdl;
begin
  FindClose(Search^);
  Dispose(Search);
  Result := 0;
end;

exports
  FsInit, FsSetDefaultParams, FsFindFirst, FsFindNext, FsFindClose;

end.
