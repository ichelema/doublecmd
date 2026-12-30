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
  - on the local file system the list root stays CurrentPath, as before;
  - switching from an expanded tree to the brief, columns or thumbnails view
    lists the current directory only, with the cursor on the directory that
    contained it, while a cloned tree keeps its expanded directories;
  - with lists loaded in threads a slow directory does not block the GUI
    thread, neither when it is expanded nor when the view is reloaded;
  - entering a directory from the tree does not re-apply the expansion of the
    previous path to the new list;
  - changing directories does not leak threads.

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
  uFileView, uFileViewNotebook, uTreeFileView, uBriefFileView,
  uColumnsFileView, uThumbFileView, uPixMapManager, uFile,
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

procedure CheckActive(View: TFileView; const ActivePath: String);
var
  Active: TFile;
begin
  Active := View.CloneActiveFile;
  try
    Check(Assigned(Active) and (Active.FullPath = ActivePath), 'cursor on ' + ActivePath);
  finally
    Active.Free;
  end;
end;

procedure PressKey(View: TTreeFileView; const ActivePath: String; AKey: Word);
var
  Key: Word;
begin
  View.SetActiveFilename(ActivePath);
  CheckActive(View, ActivePath);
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

    View.SetActiveFilename('/dir1/child.txt');
    CheckListRoot(View, '/dir1/', 1, 'active file in an expanded directory');

    Mark(View, '/dir1/child.txt');
    Mark(View, '/dir1/other.txt');
    CheckListRoot(View, '/dir1/', 2, 'selection in one expanded directory');
    Mark(View, '/top.txt');
    CheckListRoot(View, '/', 3, 'selection across directories');
    View.MarkFiles(False);

    View.SetActiveFilename('/top.txt');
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

{ Handles GUI messages until the view is idle and FullPath is (not) listed. }
procedure WaitListed(View: TTreeFileView; const FullPath: String; Expected: Boolean;
  const MessageText: String);
var
  Limit: QWord;
begin
  Limit := GetTickCount64 + 5000;
  repeat
    Application.ProcessMessages;
    CheckSynchronize(5);
    if (not View.isLoadProcessing) and (not View.isCreateWorkerWorking) and
       (Listed(View, FullPath) = Expected) then
      Exit;
  until GetTickCount64 > Limit;
  raise Exception.Create('timeout: ' + MessageText);
end;

function ThreadCount: Integer;
var
  Search: TSearchRec;
begin
  Result := 0;
  if FindFirst('/proc/self/task/*', faDirectory, Search) = 0 then
  repeat
    if Search.Name[1] <> '.' then Inc(Result);
  until FindNext(Search) <> 0;
  FindClose(Search);
end;

procedure TestNonBlocking(const PluginPath: String);
const
  MaxBlocked = 300;  // the plugin needs 700 ms to list "slow"
var
  Form: TForm;
  Notebook: TFileViewNotebook;
  View: TTreeFileView;
  Started: QWord;
  I, Threads: Integer;
begin
  gListFilesInThread := True;
  Form := TForm.CreateNew(nil);
  try
    Notebook := TFileViewNotebook.Create(Form, fpLeft);
    View := TTreeFileView.Create(Notebook.AddPage,
      TWfxPluginFileSource.Create(PluginPath, 'treeview_wfx'), '/', []);
    WaitListed(View, '/slow', True, 'WFX root is listed in a thread');

    Started := GetTickCount64;
    PressKey(View, '/slow', VK_RIGHT);
    Check(GetTickCount64 - Started < MaxBlocked, 'expanding does not block the GUI thread');
    WaitListed(View, '/slow/inner.txt', True, 'slow directory expands');

    PressKey(View, '/slow', VK_LEFT);
    PressKey(View, '/slow', VK_RIGHT);
    PressKey(View, '/slow', VK_LEFT);
    Started := GetTickCount64;
    repeat
      Application.ProcessMessages;
      CheckSynchronize(5);
    until GetTickCount64 - Started > 1500;
    Check(not Listed(View, '/slow/inner.txt'), 'collapsed while loading: stays collapsed');

    PressKey(View, '/slow', VK_RIGHT);
    WaitListed(View, '/slow/inner.txt', True, 'slow directory expands again');
    View.SetActiveFilename('/slow/inner.txt');
    Started := GetTickCount64;
    View.Reload(True);
    Application.ProcessMessages;
    Check(GetTickCount64 - Started < MaxBlocked, 'reloading does not block the GUI thread');
    WaitListed(View, '/slow/inner.txt', True, 'expansion survives a reload in a thread');
    CheckActive(View, '/slow/inner.txt');

    PressKey(View, '/dir1', VK_RIGHT);
    WaitListed(View, '/dir1/sub', True, 'directory expands in a thread');
    PressKey(View, '/dir1/sub', VK_RIGHT);
    WaitListed(View, '/dir1/sub/deep.txt', True, 'nested directory expands in a thread');
    View.ChooseFileInNewThread(View.DisplayFiles[IndexOfPath(View, '/dir1')]);
    WaitListed(View, '/top.txt', False, 'enter a directory');
    Check(ExcludeTrailingPathDelimiter(View.CurrentPath) = '/dir1', 'current path changed');
    Check(Listed(View, '/dir1/sub') and not Listed(View, '/dir1/sub/deep.txt'),
      'the new list is not expanded');
    Check(not TTreeViewAccess(View).NeedsReload('/dir1/sub/'), 'expansion state is cleared');

    Threads := ThreadCount;
    for I := 1 to 20 do
    begin
      View.ChooseFileInNewThread(View.DisplayFiles[0]);  // '..'
      WaitListed(View, '/top.txt', True, 'go to parent');
      View.ChooseFileInNewThread(View.DisplayFiles[IndexOfPath(View, '/dir1')]);
      WaitListed(View, '/top.txt', False, 'enter a directory again');
    end;
    Check(ThreadCount <= Threads + 2,
      Format('no leaked threads: %d before, %d after', [Threads, ThreadCount]));
  finally
    Form.Free;
    gListFilesInThread := False;
  end;
end;

procedure CheckSwitchedView(Tree: TTreeFileView; View: TFileView; const Root: String);
var
  I: Integer;
begin
  Application.ProcessMessages;
  for I := 0 to View.DisplayFiles.Count - 1 do
    Check(View.DisplayFiles[I].FSFile.Path = Root, Format('%s lists only the current directory: %s',
      [View.ClassName, View.DisplayFiles[I].FSFile.FullPath]));
  Check(Listed(View, Root + 'dir1') and Listed(View, Root + 'top.txt'),
    View.ClassName + ' lists the current directory');
  CheckActive(View, Root + 'dir1');
  Check(Listed(Tree, Root + 'dir1' + PathDelim + 'sub' + PathDelim + 'deep.txt'),
    'the tree is not changed by ' + View.ClassName);
end;

procedure TestSwitchView(Notebook: TFileViewNotebook; Tree: TTreeFileView; const Root: String);
var
  Deep: String;
  Copied: TTreeFileView;
begin
  Deep := Root + 'dir1' + PathDelim + 'sub' + PathDelim + 'deep.txt';
  PressKey(Tree, Root + 'dir1' + PathDelim + 'sub', VK_RIGHT);
  Tree.SetActiveFilename(Deep);
  CheckActive(Tree, Deep);

  CheckSwitchedView(Tree, TBriefFileView.Create(Notebook.AddPage, Tree), Root);
  CheckSwitchedView(Tree, TColumnsFileView.Create(Notebook.AddPage, Tree, EmptyStr), Root);
  CheckSwitchedView(Tree, TThumbFileView.Create(Notebook.AddPage, Tree), Root);

  Copied := TTreeFileView.Create(Notebook.AddPage, Tree);
  Application.ProcessMessages;
  Check(Listed(Copied, Deep), 'a cloned tree stays expanded');
  CheckActive(Copied, Deep);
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
    View.SetActiveFilename(Root + 'dir1' + PathDelim + 'child.txt');
    CheckListRoot(View, Root, 1, 'local list root stays CurrentPath');
    TestSwitchView(Notebook, View, Root);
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
    ForceDirectories(Root + 'dir2') and ForceDirectories(Root + 'slow'),
    'create fixture directories');
  TouchFile(Root + 'slow' + PathDelim + 'inner.txt');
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
  TestNonBlocking(PluginPath);
  WriteLn('PASS: tree view on WFX regression');
end.
