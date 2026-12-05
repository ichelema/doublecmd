{
  Tree file view on a WFX plugin file source (SFTP via the FTP plugin).

  Builds a TTreeFileView on a TWfxPluginFileSource backed by the local test
  plugin tests/treeview_wfx_plugin.lpr and asserts that:
  - directories expand (Right key), nest and collapse (Left key);
  - the expansion survives a reload;
  - a file source reload of an expanded directory reloads the tree, because
    WFX has no watcher and operations reload only the directory they touch;
  - CloneSelectedOrActiveFiles roots files of one expanded directory at that
    directory, because view, edit and pack copy them to a temporary folder
    as TempRoot + Name and map them back from the list path;
  - files of different directories keep CurrentPath as list root;
  - on the local file system the list root stays CurrentPath, as before.

  Build and run from the repository root:

    fpc -Fusdk -Fisdk -FU<out> -o<out>/treeview_wfx.wfx tests/treeview_wfx_plugin.lpr
    lazbuild --ws=qt6 tests/treeview_wfx_regression.lpi
    QT_QPA_PLATFORM=offscreen units/x86_64-linux-treeview-wfx-tests/treeview_wfx_regression \
      --config-dir=<empty scratch directory> --plugin=<out>/treeview_wfx.wfx
}
program treeview_wfx_regression;

{$mode objfpc}{$H+}
{$R ../src/doublecmd.res}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLType, uGlobs, uGlobsPaths,
  uFileView, uFileViewNotebook, uTreeFileView, uPixMapManager, uFile,
  uFileSource, uFileSystemFileSource, uWfxPluginFileSource, uCryptProc,
  uDisplayFile, uFilePanelSelect;

type
  TTreeViewAccess = class(TTreeFileView);

procedure Check(Value: Boolean; const MessageText: String);
begin
  if not Value then
    raise Exception.Create(MessageText);
end;

procedure TouchFile(const FileName: String);
begin
  with TFileStream.Create(FileName, fmCreate) do Free;
end;

function IndexOfPath(View: TFileView; const FullPath: String): Integer;
var
  I: Integer;
begin
  for I := 0 to View.DisplayFiles.Count - 1 do
    if View.DisplayFiles[I].FSFile.FullPath = FullPath then
      Exit(I);
  Result := -1;
end;

function Listed(View: TFileView; const FullPath: String): Boolean;
begin
  Result := IndexOfPath(View, FullPath) >= 0;
end;

procedure PressKey(View: TTreeFileView; const ActivePath: String; AKey: Word);
var
  Key: Word;
  Active: TFile;
begin
  View.SetActiveFile(ActivePath);
  Active := View.CloneActiveFile;
  try
    Check(Assigned(Active) and (Active.FullPath = ActivePath), 'cursor on ' + ActivePath);
  finally
    Active.Free;
  end;
  Key := AKey;
  TTreeViewAccess(View).DoHandleKeyDown(Key, []);
end;

procedure Mark(View: TFileView; const FullPath: String);
begin
  Check(Listed(View, FullPath), 'listed before selection: ' + FullPath);
  View.MarkFile(View.DisplayFiles[IndexOfPath(View, FullPath)], True);
end;

procedure CheckListRoot(View: TFileView; const ExpectedPath: String;
  ExpectedCount: Integer; const MessageText: String);
var
  Files: TFiles;
begin
  Files := View.CloneSelectedOrActiveFiles;
  try
    Check((Files.Count = ExpectedCount) and (Files.Path = ExpectedPath),
      Format('%s: path "%s", %d file(s)', [MessageText, Files.Path, Files.Count]));
  finally
    Files.Free;
  end;
end;

function CreateView(Notebook: TFileViewNotebook; AFileSource: IFileSource;
  const APath: String): TTreeFileView;
begin
  Result := TTreeFileView.Create(Notebook.AddPage, AFileSource, APath, []);
  Result.Reload(True);
  Application.ProcessMessages;
  Check(Result.CurrentPath = APath, 'view opened on ' + APath);
end;

procedure TestWfx(const PluginPath, Root: String);
var
  Form: TForm;
  Notebook: TFileViewNotebook;
  View: TTreeFileView;
begin
  Form := TForm.CreateNew(nil);
  try
    Notebook := TFileViewNotebook.Create(Form, fpLeft);
    View := CreateView(Notebook, TWfxPluginFileSource.Create(PluginPath, 'treeview_wfx'), '/');
    Check(Listed(View, '/dir1') and Listed(View, '/top.txt'), 'WFX root is listed');

    PressKey(View, '/dir1', VK_RIGHT);
    Check(Listed(View, '/dir1/child.txt') and Listed(View, '/dir1/sub'),
      'directory expands on a WFX file source');
    Check(IndexOfPath(View, '/dir1/child.txt') > IndexOfPath(View, '/dir1'),
      'children are listed below their parent');

    PressKey(View, '/dir1/sub', VK_RIGHT);
    Check(Listed(View, '/dir1/sub/deep.txt'), 'nested directory expands');

    // WFX has no watcher: an operation reloads the directory it touches
    Check(TTreeViewAccess(View).NeedsReload('/dir1/') and
      TTreeViewAccess(View).NeedsReload('/dir1/sub/'), 'expanded directories need a reload');
    Check(not TTreeViewAccess(View).NeedsReload('/dir2/'), 'collapsed directory needs no reload');
    TouchFile(Root + 'dir1' + PathDelim + 'added.txt');
    View.FileSource.Reload('/dir1/');
    Application.ProcessMessages;
    Check(Listed(View, '/dir1/added.txt') and Listed(View, '/dir1/sub/deep.txt'),
      'reload of an expanded directory refreshes the tree');

    View.SetActiveFile('/dir1/child.txt');
    CheckListRoot(View, '/dir1/', 1, 'active file in an expanded directory');

    Mark(View, '/dir1/child.txt');
    Mark(View, '/dir1/other.txt');
    CheckListRoot(View, '/dir1/', 2, 'selection in one expanded directory');
    Mark(View, '/top.txt');
    CheckListRoot(View, '/', 3, 'selection across directories');
    View.MarkFiles(False);

    View.SetActiveFile('/top.txt');
    CheckListRoot(View, '/', 1, 'active file in the current directory');

    PressKey(View, '/dir1', VK_LEFT);
    Check(not Listed(View, '/dir1/child.txt') and not Listed(View, '/dir1/sub/deep.txt'),
      'collapse removes the whole subtree');
    Check(not TTreeViewAccess(View).NeedsReload('/dir1/'), 'collapsed tree needs no reload');

    PressKey(View, '/dir1', VK_RIGHT);
    View.Reload(True);
    Application.ProcessMessages;
    Check(Listed(View, '/dir1/child.txt'), 'expansion survives a reload');
  finally
    Form.Free;
  end;
end;

procedure TestFileSystem(const Root: String);
var
  Form: TForm;
  Notebook: TFileViewNotebook;
  View: TTreeFileView;
begin
  Form := TForm.CreateNew(nil);
  try
    Notebook := TFileViewNotebook.Create(Form, fpLeft);
    View := CreateView(Notebook, TFileSystemFileSource.GetFileSource, Root);
    PressKey(View, Root + 'dir1', VK_RIGHT);
    Check(Listed(View, Root + 'dir1' + PathDelim + 'child.txt'), 'local directory expands');
    View.SetActiveFile(Root + 'dir1' + PathDelim + 'child.txt');
    CheckListRoot(View, Root, 1, 'local list root stays CurrentPath');
  finally
    Form.Free;
  end;
end;

var
  Scratch, PluginPath, Root: String;
begin
  WriteLn('START: tree view on WFX regression');
  if (ParamCount <> 2) or (Copy(ParamStr(1), 1, 13) <> '--config-dir=') or
     (Copy(ParamStr(2), 1, 9) <> '--plugin=') then
    raise Exception.Create('Usage: treeview_wfx_regression --config-dir=<scratch-directory> --plugin=<treeview_wfx.wfx>');
  Scratch := IncludeTrailingPathDelimiter(ExpandFileName(Copy(ParamStr(1), 14, MaxInt)));
  PluginPath := ExpandFileName(Copy(ParamStr(2), 10, MaxInt));
  Check(DirectoryExists(Scratch), 'scratch directory must already exist');
  Check(FileExists(PluginPath), 'test plugin not found: ' + PluginPath);
  Root := Scratch + 'wfxroot' + PathDelim;
  Check(not DirectoryExists(Root), 'scratch contains reserved test path ' + Root);
  Check(ForceDirectories(Root + 'dir1' + PathDelim + 'sub') and
    ForceDirectories(Root + 'dir2'), 'create fixture directories');
  TouchFile(Root + 'top.txt');
  TouchFile(Root + 'dir1' + PathDelim + 'child.txt');
  TouchFile(Root + 'dir1' + PathDelim + 'other.txt');
  TouchFile(Root + 'dir1' + PathDelim + 'sub' + PathDelim + 'deep.txt');

  Application.Initialize;
  Application.CaptureExceptions := False;
  gpCfgDir := Scratch;
  gpCmdLineCfgDir := Scratch;
  gpGlobalCfgDir := Scratch;
  gpCacheDir := Scratch + 'cache';
  gpThumbCacheDir := Scratch + 'thumbnails';
  Check(InitGlobs, 'initialize isolated test configuration');
  LoadPixMapManager;
  InitPasswordStore;
  gListFilesInThread := False;
  gWatchDirs := [];

  TestWfx(PluginPath, Root);
  TestFileSystem(Root);
  WriteLn('PASS: tree view on WFX regression');
end.
