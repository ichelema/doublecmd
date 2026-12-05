unit uSyncDirsService;

{$mode ObjFPC}{$H+}
{$interfaces CORBA}
{$modeswitch nestedprocvars}

interface

uses
  Classes, SysUtils, SysConst, syncobjs, IntegerList,
  LazFileUtils,
  DCStrUtils, DCOSUtils, DCClassesUtf8, uDCUtils, uAdministrator,
  uDebug, uGlobs,
  uFile, uFileProperty,
  uFileSource, uFileSourceManager, uFileSourceUtil, uFileSystemFileSource,
  uFileSourceOperation, uFileSourceCopyOperation, uFileSourceOperationTypes,
  uSyncDirsModel;

const
  SYNC_REC_STATE_SYMBOL: array[TSyncRecState] of String = (
    '?',
    '=',
    '!=',
    '<-',
    '->',
    'X_',
    '_X',
    'XX',
    '',

    'ERR(NextAction)',
    'ERR(NoAction)',
    'ERR(DEL)'
  );

type

  TDoubleFileSources = array [TDoubleSide] of IFileSource;

  TDoublePaths = array [TDoubleSide] of String;

  TDoubleFiles = array [TDoubleSide] of TFiles;

  { TSyncDirsOperationHandle }

  TSyncDirsOperationHandle = procedure ( const operation: TFileSourceOperation; const state: TFileSourceOperationState ) is nested;

  { TSyncDirsUtil }

  TSyncDirsUtil = class
  public
    class function consultCopyOperation(var params: TFileSourceConsultParams): Boolean;
    class function consultAndConfirmCopyOperation(var params: TFileSourceConsultParams): Boolean;
    class function supportsSyncDirs(const sourceFS: IFileSource; const targetFS: IFileSource): Boolean;
    class function supportsCompareByContent(const fileSources: TDoubleFileSources): Boolean; inline;
    class function supportsVerify(const fileSources: TDoubleFileSources): Boolean; inline;
    class function supportsCopyProperties(const fileSources: TDoubleFileSources): Boolean; inline;
    class function isBothFileSystemFileSource(const fileSources: TDoubleFileSources): Boolean; inline;
    class function listDirectory(const fs: IFileSource; const path: String; out files: TFiles): Boolean;
    class function isLiveDirectoryEmpty(const fs: IFileSource; const path: String; out isEmpty: Boolean): Boolean;
    class function deleteEmptyDirectory(const fs: IFileSource; const path: String; out removed: Boolean): Boolean;
  public
    class procedure filterFlatListWithFlags(
      const fullTree: TTwoLevelTree;
      const filterList: TFlatDirFileList;
      const filterFlags: TFilterFlags );

    class function selectionToStringList(
      const filteredList: TFlatDirFileList;
      const indexes: TIntegerList;
      const option: TSyncDirsCompareOption ): TStringList;
  public
    class function copyFiles(
      const sourceFS: IFileSource;
      const targetFS: IFileSource;
      var files: TFiles;
      const targetPath: String;
      const operationHandle: TSyncDirsOperationHandle ): Boolean;
    class function deleteFiles(
      const fs: IFileSource;
      var files: TFiles;
      const operationHandle: TSyncDirsOperationHandle ): Boolean;
    class function forceDirectories(
      const childRec: TSyncRec;
      const fullTree: TTwoLevelTree;
      const side: TDoubleSide;
      const fs: IFileSource;
      const baseDir: String ): Boolean;
    class function copyProperties(
      const targetFS: IFileSource;
      const sourceFile: TFile;
      const targetFile: TFile;
      const attrs: TCopyAttributesOptions ): Boolean;
  end;

  { ISyncDirsFileProcessorWithUI }

  ISyncDirsFileProcessorWithUI = interface
    function fileProcessorWithUICopyFiles(
      const sourceFS: IFileSource;
      const targetFS: IFileSource;
      var files: TFiles;
      const targetPath: String): Boolean;
    function fileProcessorWithUIDeleteFiles(
      const fs: IFileSource;
      var files: TFiles): Boolean;
    function fileProcessorWithUICopyProperties(
      const targetFS: IFileSource;
      const sourceFile: TFile;
      const targetFile: TFile;
      const attrs: TCopyAttributesOptions ): Boolean;
  end;

  { TSyncDirsSortService }

  TSyncDirsSortService = class
  private
    _sortIndex: Integer;
    _sortDesc: Boolean;
  public
    procedure sortTree( const tree: TTwoLevelTree );
    procedure sortDirItem( const dirItem: TTwoLevelTreeDirItem );

    property sortIndex: Integer write _sortIndex;
    property sortDesc: Boolean write _sortDesc;
  end;

  { ISyncDirsCommonCallback }

  ISyncDirsCommonCallback = interface
    function commonCheckRunning( const processMessages: Boolean = False ): Boolean;
  end;

  { TSyncDirsCommonService }

  TSyncDirsCommonService = class
  private
    _callback: ISyncDirsCommonCallback;
    _fileProcessor: ISyncDirsFileProcessorWithUI;
    _filteredList: TFlatDirFileList;
    _fileSources: TDoubleFileSources;
  public
    constructor Create( const callback: ISyncDirsCommonCallback; const fileProcessor: ISyncDirsFileProcessorWithUI; const filteredList: TFlatDirFileList; const fileSources: TDoubleFileSources );
    function delete( const indexes: TIntegerList; const deleteLeft: Boolean; const deleteRight: Boolean ): Boolean;
    function deleteAllEmptyDirs( const side: TDoubleSide ): Boolean;
    procedure copyProperties( const indexes: TIntegerList; const targetSide: TDoubleSide; const attrs: TCopyAttributesOptions);

    property leftFS: IFileSource read _fileSources[dsLeft];
    property rightFS: IFileSource read _fileSources[dsRight];
  end;

  { ISyncDirsTreeBuilderCallback }

  ISyncDirsTreeBuilderCallback = interface( ISyncDirsCommonCallback )
    function treeBuilderMaskFilt( const f: TFile ): Boolean;
    procedure onTreeBuilderUpdateProgress( const percent: Integer );
  end;

  { TSyncDirsTreeBuilder }

  TSyncDirsTreeBuilder = class
  private
    _callback: ISyncDirsTreeBuilderCallback;
    _sortedService: TSyncDirsSortService;
    _compareOption: TSyncDirsCompareOption;
    _fileSources: TDoubleFileSources;
    _basePaths: TDoublePaths;
    _selectedList: TStringListEx;
    _lastError: String;
  private
    procedure fillSelectedList( const fileSources: TDoubleFileSources; const selectedFiles: TDoubleFiles );
    function isSelectedFile( const fs: IFileSource; const f: TFile ): Boolean;
  public
    constructor Create(
      const callback: ISyncDirsTreeBuilderCallback;
      const sortService: TSyncDirsSortService;
      const compareOption: TSyncDirsCompareOption;
      const fileSources: TDoubleFileSources;
      const basePaths: TDoublePaths );
    destructor Destroy; override;
    function build( const FFullTree: TTwoLevelTree; const selectedFiles: TDoubleFiles ): Boolean;

    property lastError: String read _lastError;
  end;

  { TSyncDirsSynchronizer }

  TSyncDirsSynchronizer = class
  private
    _callback: ISyncDirsCommonCallback;
    _fileProcessor: ISyncDirsFileProcessorWithUI;
    _filteredList: TFlatDirFileList;
    _fileSources: TDoubleFileSources;
    _basePaths: TDoublePaths;
  public
    constructor Create(
      const callback: ISyncDirsCommonCallback;
      const fileProcessor: ISyncDirsFileProcessorWithUI;
      const filteredList: TFlatDirFileList;
      const fileSources: TDoubleFileSources;
      const basePaths: TDoublePaths );
    function count: TSyncDirsSyncCount;
    function sync( const syncFlags: TSyncDirsSyncFlags ): Boolean;

    property leftFS: IFileSource read _fileSources[dsLeft];
    property rightFS: IFileSource read _fileSources[dsRight];
  end;

  { ISyncDirsCheckContentThreadCallback }

  ISyncDirsCheckContentThreadCallback = interface( ISyncDirsCommonCallback )
    procedure onCheckContentThreadStart;
    procedure onCheckContentThreadFinish;
    procedure onCheckContentThreadReapplyFilter;
    procedure onCheckContentThreadCountUpdated( const totalInc: Integer; const equalInc: Integer; const notEqInc: Integer );
  end;

  { TSyncDirsCheckContentThread }

  TSyncDirsCheckContentThread = class( TThread )
  private
    _fullTree: TTwoLevelTree;
    _filterFlags: TFilterFlags;
    _callback: ISyncDirsCheckContentThreadCallback;
    _mutex: TCriticalSection;
    _statistics: TFileSourceCopyOperationStatistics;
  protected
    procedure Execute; override;
    procedure UpdateStatistics(var NewStatistics: TFileSourceCopyOperationStatistics);
  public
    constructor Create(const fullTree: TTwoLevelTree; const filterFlags: TFilterFlags; const callback: ISyncDirsCheckContentThreadCallback);
    destructor Destroy; override;
    function RetrieveStatistics: TFileSourceCopyOperationStatistics;
  end;

  function otherSide(const side: TDoubleSide): TDoubleSide; inline;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  uFileSourceProperty, uFileSourceListOperation, uWfxPluginFileSource, uShowMsg, uLng
  {$IF DEFINED(UNIX) AND NOT (DEFINED(DARWIN) OR DEFINED(HAIKU))}
  , uGioFileSource, uGio, uGio2, uGLib2, uGObject2, uGioFileSourceUtil
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  , uShellFileSource
  {$ENDIF};

function otherSide(const side: TDoubleSide): TDoubleSide;
begin
  if side = dsLeft then
    Result:= dsRight
  else
    Result:= dsLeft;
end;

{ TSyncDirsUtil }

class function TSyncDirsUtil.consultCopyOperation( var params: TFileSourceConsultParams ): Boolean;
begin
  Result:= False;
  params.operationType:= fsoCopy;
  FileSourceManager.consultOperation(params);
  if params.consultResult <> fscrSuccess then
    Exit;
  if params.operationTemp then
    Exit;
  Result:= True;
end;

class function TSyncDirsUtil.consultAndConfirmCopyOperation( var params: TFileSourceConsultParams ): Boolean;
begin
  Result:= False;
  if consultCopyOperation(params) then
    FileSourceManager.confirmOperation(params);
  if params.consultResult <> fscrSuccess then
    Exit;
  if params.operationTemp then
    Exit;
  Result:= True;
end;

class function TSyncDirsUtil.supportsSyncDirs(
  const sourceFS: IFileSource;
  const targetFS: IFileSource): Boolean;
var
  params: TFileSourceConsultParams;
begin
  // WFX and Windows Shell listings give no reliable complete-enumeration signal
  Result:= False;
  if sourceFS.IsClass(TWfxPluginFileSource) or targetFS.IsClass(TWfxPluginFileSource) then
    Exit;
  {$IFDEF MSWINDOWS}
  if sourceFS.IsClass(TShellFileSource) or targetFS.IsClass(TShellFileSource) then
    Exit;
  {$ENDIF}
  if NOT (fsoList in sourceFS.GetOperationsTypes) or
     NOT (fsoList in targetFS.GetOperationsTypes) then
    Exit;
  params:= Default(TFileSourceConsultParams);
  params.sourceFS:= sourceFS;
  params.targetFS:= targetFS;
  Result:= consultCopyOperation(params) and Assigned(params.resultFS);
  if NOT Result then
    Exit;
  params:= Default(TFileSourceConsultParams);
  params.sourceFS:= targetFS;
  params.targetFS:= sourceFS;
  Result:= consultCopyOperation(params) and Assigned(params.resultFS);
end;

class function TSyncDirsUtil.supportsCompareByContent( const fileSources: TDoubleFileSources ): Boolean;
begin
  Result:= self.isBothFileSystemFileSource(fileSources);
end;

class function TSyncDirsUtil.supportsVerify( const fileSources: TDoubleFileSources ): Boolean;
begin
  Result:= self.isBothFileSystemFileSource(fileSources);
end;

class function TSyncDirsUtil.supportsCopyProperties( const fileSources: TDoubleFileSources ): Boolean;
begin
  Result:= self.isBothFileSystemFileSource(fileSources);
end;

class function TSyncDirsUtil.isBothFileSystemFileSource( const fileSources: TDoubleFileSources ): Boolean;
begin
  Result:= fileSources[dsLeft].IsClass(TFileSystemFileSource) AND fileSources[dsRight].IsClass(TFileSystemFileSource);
end;

// unlike IFileSource.GetFiles(), fails if the listing is incomplete
class function TSyncDirsUtil.listDirectory(const fs: IFileSource;
  const path: String; out files: TFiles): Boolean;
var
  operation: TFileSourceOperation;
  listOperation: TFileSourceListOperation;
  listPath: String;
begin
  files:= nil;
  Result:= False;
  if fs.IsClass(TWfxPluginFileSource) then
    Exit;
  {$IFDEF MSWINDOWS}
  if fs.IsClass(TShellFileSource) then
    Exit;
  {$ENDIF}
  {$IFDEF UNIX}
  if fspDirectAccess in fs.Properties then
    if fpAccess(PChar(fs.GetRealPath(path)), R_OK or X_OK) <> 0 then
      Exit;
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  if fspDirectAccess in fs.Properties then
    if NOT mbFileAccess(fs.GetRealPath(path), fmOpenRead) then
      Exit;
  {$ENDIF}
  listPath:= path;
  {$IF DEFINED(UNIX) AND NOT (DEFINED(DARWIN) OR DEFINED(HAIKU))}
  if fs.IsClass(TGioFileSource) and StrBegins(listPath, fs.CurrentAddress) then
    Delete(listPath, 1, Length(fs.CurrentAddress));
  {$ENDIF}
  operation:= fs.CreateListOperation(listPath);
  if NOT Assigned(operation) then
    Exit;
  try
    if NOT (operation is TFileSourceListOperation) then
      Exit;
    listOperation:= TFileSourceListOperation(operation);
    listOperation.Execute;
    if listOperation.Result <> fsorFinished then
      Exit;
    files:= listOperation.ReleaseFiles;
    Result:= Assigned(files);
  finally
    operation.Free;
  end;
end;

class function TSyncDirsUtil.isLiveDirectoryEmpty(const fs: IFileSource;
  const path: String; out isEmpty: Boolean): Boolean;
var
  files: TFiles;
  i: Integer;
begin
  isEmpty:= False;
  Result:= listDirectory(fs, path, files);
  if NOT Result then
    Exit;
  try
    isEmpty:= True;
    for i:= 0 to files.Count-1 do
      if (files[i].Name <> '.') and (files[i].Name <> '..') then
      begin
        isEmpty:= False;
        Break;
      end;
  finally
    files.Free;
  end;
end;

// removes the directory only if a fresh listing is empty, never recursively;
// a non-empty directory is kept and is not an error
class function TSyncDirsUtil.deleteEmptyDirectory(const fs: IFileSource;
  const path: String; out removed: Boolean): Boolean;
var
  empty: Boolean;
  {$IF DEFINED(UNIX) AND NOT (DEFINED(DARWIN) OR DEFINED(HAIKU))}
  fileHandle: PGFile;
  error: PGError;
  uri: String;
  {$ENDIF}
begin
  removed:= False;
  Result:= False;
  if NOT isLiveDirectoryEmpty(fs, path, empty) then
    Exit;
  if NOT empty then
    Exit(True);
  if fs.IsClass(TFileSystemFileSource) then begin
    Result:= RemoveDirectoryUAC(fs.GetRealPath(path));
    removed:= Result;
    Exit;
  end;
  {$IF DEFINED(UNIX) AND NOT (DEFINED(DARWIN) OR DEFINED(HAIKU))}
  if fs.IsClass(TGioFileSource) then
  begin
    uri:= path;
    if NOT StrBegins(uri, fs.CurrentAddress) then
      uri:= fs.CurrentAddress + uri;
    fileHandle:= GioNewFile(uri);
    if NOT Assigned(fileHandle) then
      Exit;
    error:= nil;
    try
      Result:= g_file_delete(fileHandle, nil, @error);
      removed:= Result;
      if Assigned(error) then
        ShowError(error);
    finally
      g_object_unref(PGObject(fileHandle));
    end;
    Exit;
  end;
  {$ENDIF}
  // e.g. WCX deletes directories recursively by wildcard
  msgWarning(rsMsgErrNotSupported);
end;

class procedure TSyncDirsUtil.filterFlatListWithFlags(
  const fullTree: TTwoLevelTree;
  const filterList: TFlatDirFileList;
  const filterFlags: TFilterFlags );

  function isMatching(const rec: TSyncRec): Boolean;
  begin
    if rec.state = srsDeleted then
      Exit(False);

    Result:=
      ((rec.hasFileOnOnlyOneSide and (ffSingle in filterFlags)) or
       (rec.hasFilesOnBothSides and (ffDuplicate in filterFlags)))
       and
       (((rec.state = srsCopyToLeft) or (rec.action = srsCopyToLeft)) and (ffCopyLeft in filterFlags) or
        ((rec.state = srsCopyToRight) or (rec.action = srsCopyToRight)) and (ffCopyRight in filterFlags) or
        (rec.state = srsDeleteLeft) and (ffCopyRight in filterFlags) or
        (rec.state = srsDeleteRight) and (ffCopyLeft in filterFlags) or
        (rec.state = srsEqual) and (ffEqual in filterFlags) or
        (rec.state = srsNotEq) and (ffNotEqual in filterFlags) or
        (rec.state = srsUnknown) and (ffUnknown in filterFlags));
  end;

  function isDirMatching(const syncRec: TSyncRec): Boolean;
  begin
    if syncRec.state = srsDeleted then begin
      Result:= False;
    end else if syncRec.state = srsDoNothing then begin
      Result:= True;
    end else begin
      Result:= isMatching(syncRec);
    end;
  end;

var
  dirIndex: Integer;
  fileIndex: Integer;
  rec: TSyncRec;
  currentDirItem: TTwoLevelTreeDirItem;
  currentDirPath: String;
begin
  filterList.Clear;
  for dirIndex:= 0 to fullTree.Count-1 do begin
    currentDirItem:= fullTree.dirItem( dirIndex );
    currentDirPath:= fullTree.dirPath( dirIndex );
    if currentDirPath <> EmptyStr then begin
      rec:= currentDirItem.dirSyncRec;
      if isDirMatching(rec) then
        filterList.addPath( IncludeTrailingPathDelimiter(currentDirPath), rec );
    end;
    for fileIndex:= 0 to currentDirItem.fileCount-1 do begin
      rec:= currentDirItem.getSyncRec( fileIndex );
      if isMatching(rec) then
        filterList.addPath( currentDirItem.files[fileIndex], rec );
    end;
  end;
  filterList.clearInvisibleDirs;
end;

class function TSyncDirsUtil.selectionToStringList(
  const filteredList: TFlatDirFileList;
  const indexes: TIntegerList;
  const option: TSyncDirsCompareOption ): TStringList;

  procedure PrintRow(sl: TStringList; R: Integer);
  var
    s: string;
    rec: TSyncRec;
  begin
    rec := filteredList.getSyncRec(R);
    if rec.isDir then
    begin
      s := filteredList.path(R);
      if cfEmptyDirs in option.flags then begin
        if rec.state <> srsDoNothing then
          s := s + #9#9#9 + SYNC_REC_STATE_SYMBOL[rec.action];
      end;
    end
    else
    begin
      if rec.hasLeftFile then begin
        s := filteredList.path(R) + #9 +
             IntToStrTS(rec.leftFile.Size) + #9 +
             FormatDateTime(gDateTimeFormatSync, rec.leftFile.ModificationTime);
      end else begin
        s := #9#9;
      end;
      s := s + #9 + SYNC_REC_STATE_SYMBOL[rec.action] + #9;
      if rec.hasRightFile then begin
        s := s +
             FormatDateTime(gDateTimeFormatSync, rec.rightFile.ModificationTime) + #9 +
             IntToStrTS(rec.rightFile.Size) + #9 +
             filteredList.path(R);
      end;
    end;
    sl.Add(s);
  end;

var
  sl: TStringList;
  i: Integer;
begin
  sl:= TStringList.Create;
  for i in indexes do
    PrintRow( sl, i );
  Result:= sl;
end;

class function TSyncDirsUtil.copyFiles(
  const sourceFS: IFileSource;
  const targetFS: IFileSource;
  var files: TFiles;
  const targetPath: String;
  const operationHandle: TSyncDirsOperationHandle ): Boolean;
var
  params: TFileSourceConsultParams;
  fsOperation: TFileSourceOperation;
begin
  Result:= False;
  if (files = nil) or (files.Count = 0) then
    Exit;
  files.Path:= files[0].Path;

  params:= Default(TFileSourceConsultParams);
  params.sourceFS:= sourceFS;
  params.targetFS:= targetFS;
  params.files:= files;
  params.targetPath:= targetPath;
  Result:= TSyncDirsUtil.consultAndConfirmCopyOperation(params) and Assigned(params.resultFS);
  if NOT Result then
    Exit;

  // Determine fsOperation type
  fsOperation:= nil;
  case params.resultOperationType of
    fsoCopy:
      begin
        // Copy within the same file source.
        fsOperation := params.resultFS.CreateCopyOperation(
                         params.files,
                         params.resultTargetPath ) as TFileSourceCopyOperation;
      end;
    fsoCopyOut:
      begin
        // CopyOut to filesystem.
        fsOperation := params.resultFS.CreateCopyOutOperation(
                         targetFS,
                         params.files,
                         params.resultTargetPath) as TFileSourceCopyOperation;
      end;
    fsoCopyIn:
      begin
        // CopyIn from filesystem.
        fsOperation := params.resultFS.CreateCopyInOperation(
                         sourceFS,
                         params.files,
                         params.resultTargetPath) as TFileSourceCopyOperation;
      end;
  end;
  files:= params.files;
  Result:= Assigned(fsOperation);
  if NOT Result then
    Exit;
  // a skipped file must stop the synchronization before later deletions
  fsOperation.AbortOnSkip:= True;

  try
    operationHandle( fsOperation, TFileSourceOperationState.fsosStarting );
    try
      fsOperation.Execute;
      Result := fsOperation.Result = fsorFinished;
    finally
      operationHandle( fsOperation, TFileSourceOperationState.fsosStopped );
    end;
  finally
    FreeAndNil(fsOperation);
  end;
end;

class function TSyncDirsUtil.deleteFiles(
  const fs: IFileSource;
  var files: TFiles;
  const operationHandle: TSyncDirsOperationHandle ): Boolean;
var
  fsOperation: TFileSourceOperation;
begin
  Result:= True;
  if files.Count = 0 then
    Exit;

  files.Path:= files[0].Path;
  fsOperation:= fs.CreateDeleteOperation(files);
  Result:= Assigned( fsOperation );
  if NOT Result then
    Exit;
  try
    operationHandle( fsOperation, TFileSourceOperationState.fsosStarting );
    try
      fsOperation.Execute;
      Result:= fsOperation.Result = fsorFinished;
    finally
      operationHandle( fsOperation, TFileSourceOperationState.fsosStopped );
    end;
  finally
    FreeAndNil(fsOperation);
  end;
end;

class function TSyncDirsUtil.forceDirectories(
  const childRec: TSyncRec;
  const fullTree: TTwoLevelTree;
  const side: TDoubleSide;
  const fs: IFileSource;
  const baseDir: String ): Boolean;

  function doCreate( const currentRec: TSyncRec ): Boolean;
  var
    parentDirRec: TSyncRec;
    f: TFile;
    fullPath: String;
  begin
    Result:= True;
    if currentRec = nil then
      Exit;
    if currentRec.relPath = EmptyStr then
      Exit;
    f:= currentRec.filesOnSide[side];
    if Assigned(f) then
      Exit;

    parentDirRec:= fullTree.findParentDirRec( currentRec );
    Result:= doCreate( parentDirRec );
    if NOT Result then
      Exit;

    fullPath:= ExcludeBackPathDelimiter( baseDir + currentRec.relPath );
    Result:= uFileSourceUtil.CreateDirectory( fs, fullPath );
    if NOT Result then
      Exit;
    f:= fs.CreateFileObject( EmptyStr );
    f.FullPath:= fullPath;
    currentRec.filesOnSide[side]:= f;
  end;

var
  rec: TSyncRec;
begin
  Result:= True;
  rec:= childRec;
  if rec.isFile then
    rec:= fullTree.findParentDirRec( rec );
  Result:= doCreate( rec );
end;

class function TSyncDirsUtil.copyProperties(
  const targetFS: IFileSource;
  const sourceFile: TFile;
  const targetFile: TFile;
  const attrs: TCopyAttributesOptions ): Boolean;
var
  ret: TCopyAttributesOptions;
begin
  ret:= FileCopyAttrUAC( sourceFile.FullPath, targetFile.FullPath, attrs );
  Result:= ret = [];
  targetFile.ClearProperties;
  targetFS.RetrieveProperties( targetFile, fpAll, [] );
end;

{ TSyncDirsSortService }

procedure TSyncDirsSortService.sortTree( const tree: TTwoLevelTree );
var
  i: Integer;
begin
  if _sortIndex < 0 then
    Exit;
  for i:= 0 to tree.Count-1 do
    self.sortDirItem( tree.dirItem(i) );
end;

procedure TSyncDirsSortService.sortDirItem( const dirItem: TTwoLevelTreeDirItem );

  function CompareFn(sl: TStringList; i, j: Integer): Integer;
  var
    r1, r2: TSyncRec;
  begin
    if _sortIndex in [1..5] then
    begin
      r1:= dirItem.getSyncRec(i);
      r2:= dirItem.getSyncRec(j);
    end;
    case _sortIndex of
    0:
      Result := CompareStringsWithGlobalSetting(sl[i], sl[j]);
    1:
      if (r1.hasLeftFile < r2.hasLeftFile)
      or r2.hasLeftFile and (r1.leftFile.Size < r2.leftFile.Size) then
        Result := -1
      else
      if (r1.hasLeftFile > r2.hasLeftFile)
      or r1.hasLeftFile and (r1.leftFile.Size > r2.leftFile.Size) then
        Result := 1
      else
        Result := 0;
    2:
      if (r1.hasLeftFile < r2.hasLeftFile)
      or r2.hasLeftFile
      and (r1.leftFile.ModificationTime < r2.leftFile.ModificationTime) then
        Result := -1
      else
      if (r1.hasLeftFile > r2.hasLeftFile)
      or r1.hasLeftFile
      and (r1.leftFile.ModificationTime > r2.leftFile.ModificationTime) then
        Result := 1
      else
        Result := 0;
    4:
      if (r1.hasRightFile < r2.hasRightFile)
      or r2.hasRightFile
      and (r1.rightFile.ModificationTime < r2.rightFile.ModificationTime) then
        Result := -1
      else
      if (r1.hasRightFile > r2.hasRightFile)
      or r1.hasRightFile
      and (r1.rightFile.ModificationTime > r2.rightFile.ModificationTime) then
        Result := 1
      else
        Result := 0;
    5:
      if (r1.hasRightFile < r2.hasRightFile)
      or r2.hasRightFile and (r1.rightFile.Size < r2.rightFile.Size) then
        Result := -1
      else
      if (r1.hasRightFile > r2.hasRightFile)
      or r1.hasRightFile and (r1.rightFile.Size > r2.rightFile.Size) then
        Result := 1
      else
        Result := 0;
    6:
      Result := CompareStringsWithGlobalSetting(sl[i], sl[j]);
    end;
    if _sortDesc then
      Result := -Result;
  end;

  procedure QuickSort(L, R: Integer; sl: TStringList);
  var
    Pivot, vL, vR: Integer;
  begin
    if R - L <= 1 then begin // a little bit of time saver
      if L < R then
        if CompareFn(sl, L, R) > 0 then
          sl.Exchange(L, R);
      Exit;
    end;

    vL := L;
    vR := R;

    Pivot := L + Random(R - L); // they say random is best

    while vL < vR do begin
      while (vL < Pivot) and (CompareFn(sl, vL, Pivot) <= 0) do
        Inc(vL);

      while (vR > Pivot) and (CompareFn(sl, vR, Pivot) > 0) do
        Dec(vR);

      sl.Exchange(vL, vR);

      if Pivot = vL then // swap pivot if we just hit it from one side
        Pivot := vR
      else if Pivot = vR then
        Pivot := vL;
    end;

    if Pivot - 1 >= L then
      QuickSort(L, Pivot - 1, sl);
    if Pivot + 1 <= R then
      QuickSort(Pivot + 1, R, sl);
  end;

begin
  QuickSort( 0, dirItem.fileCount-1, dirItem.files );
end;

{ TSyncDirsCommonService }

constructor TSyncDirsCommonService.Create(
  const callback: ISyncDirsCommonCallback;
  const fileProcessor: ISyncDirsFileProcessorWithUI;
  const filteredList: TFlatDirFileList;
  const fileSources: TDoubleFileSources );
begin
  _callback:= callback;
  _fileProcessor:= fileProcessor;
  _filteredList:= filteredList;
  _fileSources:= fileSources;
end;

function TSyncDirsCommonService.delete(
  const indexes: TIntegerList;
  const deleteLeft: Boolean;
  const deleteRight: Boolean ): Boolean;

  function collect( const side: TDoubleSide; const dirs: Boolean ): TFiles;
  var
    i: Integer;
    rec: TSyncRec;
  begin
    Result:= TFiles.Create(EmptyStr);
    for i in indexes do begin
      rec:= _filteredList.getSyncRec( i );
      if (rec.isDir <> dirs) or NOT rec.hasFileOnSide(side) then
        continue;
      if rec.isDir and NOT (cfEmptyDirs in rec.option.flags) then
        continue;
      Result.Add( rec.filesOnSide[side].Clone );
    end;
  end;

  // the model is not changed here: the caller compares again afterwards
  function deleteSide( const side: TDoubleSide ): Boolean;
  var
    files: TFiles;
    dirs: TFiles;
    i: Integer;
    removed: Boolean;
  begin
    files:= collect( side, False );
    dirs:= collect( side, True );
    try
      Result:= True;
      if files.Count > 0 then
        Result:= _fileProcessor.fileProcessorWithUIDeleteFiles( _fileSources[side], files );
      // directories after the files, deepest first, only while still empty
      i:= dirs.Count - 1;
      while Result and (i >= 0) do begin
        Result:= TSyncDirsUtil.deleteEmptyDirectory( _fileSources[side], dirs[i].FullPath, removed );
        Dec( i );
      end;
    finally
      files.Free;
      dirs.Free;
    end;
  end;

begin
  Result:= True;
  if deleteLeft then
    Result:= deleteSide( dsLeft );
  if Result AND deleteRight then
    Result:= deleteSide( dsRight );
end;

function TSyncDirsCommonService.deleteAllEmptyDirs(const side: TDoubleSide): Boolean;
var
  fullTree: TTwoLevelTree;
  dirSyncRec: TSyncDirRec;
  dirIndex: Integer;

  function doRemoveDir: Boolean;
  var
    f: TFile;
    removed: Boolean;
  begin
    Result:= True;
    f:= dirSyncRec.filesOnSide[side];           // refers to file
    if NOT Assigned(f) then
      Exit;

    Result:= TSyncDirsUtil.deleteEmptyDirectory( _fileSources[side], f.FullPath, removed );
    if NOT (Result AND removed) then
      Exit;

    fullTree.removeFile( dirSyncRec, side );    // owns file
    if NOT dirSyncRec.hasFileOnAnySide then
      dirSyncRec.state:= srsDeleted;
    f.Free;                                     // free file
  end;

begin
  Result:= True;
  fullTree:= _filteredList.fullTree;
  for dirIndex:= fullTree.Count-1 downto 0 do begin
    dirSyncRec:= fullTree.dirItem(dirIndex).dirSyncRec;
    if dirSyncRec.state = srsDeleted then
      continue;
    if dirSyncRec.relPath = EmptyStr then
      continue;
    if dirSyncRec.isEmpty(side) then begin
      Result:= doRemoveDir;
      if NOT Result then
        break;
    end;
  end;
end;

procedure TSyncDirsCommonService.copyProperties(
  const indexes: TIntegerList;
  const targetSide: TDoubleSide;
  const attrs: TCopyAttributesOptions );
var
  i: Integer;
  rec: TSyncRec;
  sourceSide: TDoubleSide;
  ret: Boolean;
begin
  sourceSide:= otherSide( targetSide );
  for i in indexes do begin
    rec:= _filteredList.getSyncRec( i );
    if NOT rec.hasFilesOnBothSides then
      continue;
    ret:= _fileProcessor.fileProcessorWithUICopyProperties(
      _fileSources[targetSide],
      rec.filesOnSide[sourceSide],
      rec.filesOnSide[targetSide],
      attrs );
    if NOT ret then
      break;
    if NOT _callback.commonCheckRunning(True) then
      break;
  end;
end;

{ TSyncDirsTreeBuilder }

procedure TSyncDirsTreeBuilder.fillSelectedList( const fileSources: TDoubleFileSources; const selectedFiles: TDoubleFiles );
var
  side: TDoubleSide;
  i: Integer;
  filename: String;
begin
  for side:= dsLeft to dsRight do begin
    for i:= 0 to selectedFiles[side].Count-1 do begin
      filename:= GetSuitableFileName( fileSources[side], selectedFiles[side][i] );
      _selectedList.Add( filename );
    end;
  end;
end;

function TSyncDirsTreeBuilder.isSelectedFile( const fs: IFileSource; const f: TFile ): Boolean;
var
  filename: String;
begin
  filename:= GetSuitableFileName( fs, f );
  Result:= _selectedList.IndexOf(filename) >= 0;
end;

constructor TSyncDirsTreeBuilder.Create(
  const callback: ISyncDirsTreeBuilderCallback;
  const sortService: TSyncDirsSortService;
  const compareOption: TSyncDirsCompareOption;
  const fileSources: TDoubleFileSources;
  const basePaths: TDoublePaths );
begin
  _callback:= callback;
  _sortedService:= sortService;
  _compareOption:= compareOption;
  _fileSources:= fileSources;
  _basePaths:= basePaths;

  _selectedList:= TStringListEx.Create;
  _selectedList.Sorted := True;
  _selectedList.Duplicates := dupIgnore;
  _selectedList.CaseSensitive := FileNameCaseSensitive;
end;

destructor TSyncDirsTreeBuilder.Destroy;
begin
  _selectedList.Free;
end;

function TSyncDirsTreeBuilder.build( const FFullTree: TTwoLevelTree; const selectedFiles: TDoubleFiles ): Boolean;
  procedure processOneSide(
    const dirItem: TTwoLevelTreeDirItem;
    const parentDirIndex: Integer;
    const dirs: TStringList;
    const side: TDoubleSide);
  var
    dir: String;
    files: TFiles;
    fileIndex: Integer;
    f: TFile;
    rec: TSyncRec;
    recIndex: Integer;
    filename: String;
    dirFullPath: String;
    dirSyncRec: TSyncDirRec;
    currentFileSource: IFileSource;

    function isCompared: Boolean;
    begin
      Result:= _callback.treeBuilderMaskFilt(f);
      if Result and (cfOnlySelected in _compareOption.flags) and (dir=EmptyStr) then
        Result:= isSelectedFile(currentFileSource, f);
    end;

  begin
    dirSyncRec := dirItem.dirSyncRec;
    dir:= dirSyncRec.relPath;
    currentFileSource := _fileSources[side];

    dirFullPath := _basePaths[side] + dir;
    if NOT TSyncDirsUtil.listDirectory(currentFileSource, dirFullPath, files) then
      raise Exception.Create('Directory listing returned no result: ' + dirFullPath);
    try
      for fileIndex := 0 to files.Count - 1 do
      begin
        f := files.Items[fileIndex];
        if f.Name = EmptyStr then
          f.Name := currentFileSource.GetDisplayFileName(f);
        if (f.Name = '.') or (f.Name = '..') then
          continue;
        if (f.Name = EmptyStr) or (Pos('/', f.Name) > 0) or (Pos('\', f.Name) > 0) then
          raise Exception.Create('Unsafe file-source entry name: ' + f.Name);
        filename := NormalizeFileName(f.Name);
        // count every physical child: masks and selection only limit what is
        // compared; directory links are not followed
        if f.IsDirectory and NOT f.IsLink then begin
          dirSyncRec.incDirCount(side, 1);
          if isCompared then
            dirs.AddObject(filename, f.Clone);
        end else begin
          dirSyncRec.incFileCount(side, 1);
          if NOT isCompared then
            continue;
          recIndex := dirItem.indexOfFile(filename);
          if recIndex < 0 then begin
            if dirs.IndexOf(filename) >= 0 then
              raise Exception.Create('File/directory name collision: ' + filename);
            rec := TSyncFileRec.Create(_compareOption, dir, parentDirIndex);
            dirItem.addFile(filename, rec);
          end else
            rec := dirItem.getSyncRec(recIndex);
          if rec.hasFileOnSide(side) then
            raise Exception.Create('Duplicate entry: ' + filename);
          rec.filesOnSide[side]:= f.Clone;
          rec.updateState;
        end;
      end;
    finally
      files.Free;
    end;
  end;

  procedure setDirSyncRecFile(
    const dirSyncRec: TSyncDirRec;
    const leftParentDirs: TStringList;
    const rightParentDirs: TStringList);
  var
    i: Integer;
    currentDirPart: String;
  begin
    currentDirPart:= GetLastDir(dirSyncRec.relPath);
    i:= leftParentDirs.IndexOf(currentDirPart);
    if i >= 0 then begin
      dirSyncRec.leftFile:= TFile(leftParentDirs.Objects[i]);     // owns file
      leftParentDirs.Objects[i]:= nil;
    end;
    i:= rightParentDirs.IndexOf(currentDirPart);
    if i >= 0 then begin
      dirSyncRec.rightFile:= TFile(rightParentDirs.Objects[i]);   // owns file
      rightParentDirs.Objects[i]:= nil;
    end;
  end;

  procedure scanDir(
    dir: string;
    const parentDirIndex: Integer;
    const leftParentDirs: TStringList;
    const rightParentDirs: TStringList);
  var
    dirItem: TTwoLevelTreeDirItem;
    dirSyncRec: TSyncDirRec;
    currentDirIndex: Integer;
    leftDirs: TStringListEx;
    rightDirs: TStringListEx;

    procedure checkNameCollision(const dirs: TStringList);
    var
      i: Integer;
    begin
      for i:= 0 to dirs.Count - 1 do
        if dirItem.indexOfFile(dirs[i]) >= 0 then
          raise Exception.Create('File/directory name collision: ' + dirs[i]);
    end;

    procedure addFiles;
    var
      i: Integer;
      rightIndex: Integer;
      totalCount: Integer;
      dirPart: String;
    begin
      totalCount:= leftDirs.Count + rightDirs.Count;
      for i:= 0 to leftDirs.Count - 1 do begin
        if dir = '' then
          _callback.onTreeBuilderUpdateProgress( i * 100 div totalCount );
        dirPart:= leftDirs[i];
        scanDir(dir + dirPart, currentDirIndex, leftDirs, rightDirs);
        if NOT _callback.commonCheckRunning then
          Exit;
        rightIndex:= rightDirs.IndexOf(dirPart);
        if rightIndex >= 0 then begin
          rightDirs.Delete(rightIndex);
          Dec(totalCount);
        end
      end;

      for i:= 0 to rightDirs.Count-1 do begin
        if dir = '' then
          _callback.onTreeBuilderUpdateProgress( (leftDirs.Count + i) * 100 div totalCount );
        dirPart:= rightDirs[i];
        scanDir(dir + dirPart, currentDirIndex, leftDirs, rightDirs);
        if NOT _callback.commonCheckRunning then
          Exit;
      end;
    end;

  begin
    currentDirIndex:= FFullTree.indexOfDir(dir);
    if currentDirIndex < 0 then begin
      dirSyncRec:= TSyncDirRec.Create(_compareOption, dir, parentDirIndex);
      dirItem:= TTwoLevelTreeDirItem.Create(dirSyncRec);
      currentDirIndex:= FFullTree.addDir(dir, dirItem);
    end else begin
      dirItem:= FFullTree.dirItem(currentDirIndex);
      dirSyncRec:= dirItem.dirSyncRec;
    end;

    if dir <> '' then begin
      setDirSyncRecFile(dirSyncRec, leftParentDirs, rightParentDirs);
      dir:= AppendPathDelim(dir);
    end;

    leftDirs:= TStringListEx.Create;
    leftDirs.OwnsObjects:= True;
    leftDirs.CaseSensitive:= FileNameCaseSensitive;
    leftDirs.Sorted:= True;
    rightDirs:= TStringListEx.Create;
    rightDirs.OwnsObjects:= True;
    rightDirs.CaseSensitive:= FileNameCaseSensitive;
    rightDirs.Sorted:= True;
    try
      if NOT _callback.commonCheckRunning(True) then
        Exit;
      if (dir='') or dirSyncRec.hasLeftFile then
        processOneSide(dirItem, currentDirIndex, leftDirs, dsLeft);
      if (dir='') or dirSyncRec.hasRightFile then
        processOneSide(dirItem, currentDirIndex, rightDirs, dsRight);
      checkNameCollision(leftDirs);
      checkNameCollision(rightDirs);
      dirSyncRec.updateState;
      _sortedService.sortDirItem(dirItem);
      if not (cfSubdirs in _compareOption.flags) then
        Exit;
      addFiles;
    finally
      leftDirs.Free;
      rightDirs.Free;
    end;
  end;

begin
  // publish nothing unless the whole comparison completed successfully
  Result:= False;
  FFullTree.Clear;
  _lastError:= EmptyStr;
  try
    if _fileSources[dsLeft].Equals(_fileSources[dsRight]) and
       SameText(_fileSources[dsLeft].GetCurrentAddress, _fileSources[dsRight].GetCurrentAddress) and
       (PathIsInPath(_basePaths[dsLeft], _basePaths[dsRight]) or
        PathIsInPath(_basePaths[dsRight], _basePaths[dsLeft])) then
      raise Exception.Create('Comparison roots overlap');
    if (_fileSources[dsLeft].FileSystemEntryExists(_basePaths[dsLeft],
        [TFileSourceExistsOption.needDir]) = TFileSourceExistsResult.notExist) or
       (_fileSources[dsRight].FileSystemEntryExists(_basePaths[dsRight],
        [TFileSourceExistsOption.needDir]) = TFileSourceExistsResult.notExist) then
      raise Exception.Create('A comparison root does not exist or is not a directory');
    self.fillSelectedList( _fileSources, selectedFiles );
    scanDir('', -1, nil, nil);
    if NOT _callback.commonCheckRunning then
      raise Exception.Create('Directory comparison cancelled');
    Result:= True;
  except
    on E: Exception do
    begin
      _lastError:= E.Message;
      FFullTree.Clear;
    end;
  end;
end;

{ TSyncDirsSynchronizer }

constructor TSyncDirsSynchronizer.Create(
  const callback: ISyncDirsCommonCallback;
  const fileProcessor: ISyncDirsFileProcessorWithUI;
  const filteredList: TFlatDirFileList;
  const fileSources: TDoubleFileSources;
  const basePaths: TDoublePaths );
begin
  _callback:= callback;
  _fileProcessor:= fileProcessor;
  _filteredList:= filteredList;
  _fileSources:= fileSources;
  _basePaths:= basePaths;
end;

function TSyncDirsSynchronizer.count: TSyncDirsSyncCount;
var
  i: Integer;
  rec: TSyncRec;
begin
  Result:= Default( TSyncDirsSyncCount );
  for i:= 0 to _filteredList.Count-1 do begin
    rec := _filteredList.getSyncRec( i );
    case rec.action of
      srsCopyToLeft:
        begin
          Inc(Result.copyToLeftCount);
          if rec.isFile then
            Inc(Result.copyToLeftSize, rec.rightFile.Size);
        end;
      srsCopyToRight:
        begin
          Inc(Result.copyToRightCount);
          if rec.isFile then
            Inc(Result.copyToRightSize, rec.leftFile.Size);
        end;
      srsDeleteLeft:
        begin
          Inc(Result.deleteLeftCount);
        end;
      srsDeleteRight:
        begin
          Inc(Result.deleteRightCount);
        end;
      srsDeleteBoth:
        begin
          Inc(Result.deleteLeftCount);
          Inc(Result.deleteRightCount);
        end;
    end;
  end;
end;

{
  1. create directories (parents first) and copy files
  2. delete files, only after every creation and copy succeeded
  3. remove directories deepest first, only if they are still empty
  any failure or cancellation stops all subsequent steps.
}
function TSyncDirsSynchronizer.sync(const syncFlags: TSyncDirsSyncFlags): Boolean;
var
  index: Integer;
  rec: TSyncRec;

  function isRemoving( const r: TSyncRec; const side: TDoubleSide ): Boolean;
  begin
    if side = dsLeft then
      Result:= (sfDeleteLeft in syncFlags) and (r.action in [srsDeleteLeft, srsDeleteBoth])
    else
      Result:= (sfDeleteRight in syncFlags) and (r.action in [srsDeleteRight, srsDeleteBoth]);
    Result:= Result and r.hasFileOnSide(side);
  end;

  // update the model only after the deletion succeeded
  procedure commitRemove( const recIndex: Integer; const side: TDoubleSide );
  var
    r: TSyncRec;
    f: TFile;
  begin
    r:= _filteredList.getSyncRec( recIndex );
    f:= r.filesOnSide[side];                      // refers to file
    _filteredList.removeFile( recIndex, side );   // owns file
    if NOT r.hasFileOnAnySide then
      r.state:= srsDeleted;
    f.Free;                                       // free file
  end;

  function prepareCopyDir: Boolean;
  var
    sourceSide: TDoubleSide;
    targetSide: TDoubleSide;
    sourceFS: IFileSource;
    targetFS: IFileSource;
    targetPath: String;
    targetFile: TFile;
  begin
    if rec.action = srsCopyToRight then begin
      sourceSide:= dsLeft;
      targetSide:= dsRight;
    end else begin
      sourceSide:= dsRight;
      targetSide:= dsLeft;
    end;
    Result:= True;
    if rec.hasFileOnSide(targetSide) then
      Exit;
    sourceFS:= _fileSources[sourceSide];
    targetFS:= _fileSources[targetSide];
    targetPath:= _basePaths[targetSide] + rec.relPath;
    Result:= TSyncDirsUtil.forceDirectories( _filteredList.fullTree.findParentDirRec(rec),
      _filteredList.fullTree, targetSide, targetFS, _basePaths[targetSide] );
    if NOT Result then
      Exit;
    Result:= CreateDirectoryFromFile(
      targetFS,
      targetPath,
      sourceFS,
      rec.filesOnSide[sourceSide] );
    if NOT Result then
      Exit;
    targetFile:= targetFS.CreateFileObject( EmptyStr );
    targetFile.FullPath:= targetPath;
    _filteredList.addFile( index, targetSide, targetFile );
  end;

  procedure prepareCopyFile( const copyToLeftFiles: TFiles; const copyToRightFiles: TFiles );
    procedure action( const files: TFiles; const targetSide: TDoubleSide );
    var
      sourceSide: TDoubleSide;
      sourceFile: TFile;
      targetFile: TFile;
      targetPath: String;
    begin
      sourceSide:= otherSide( targetSide );
      sourceFile:= rec.filesOnSide[sourceSide].Clone;
      files.Add( sourceFile );
      targetPath:= _basePaths[targetSide] + rec.relPath;
      targetFile:= _fileSources[targetSide].CreateFileObject( targetPath );
      targetFile.Name:= sourceFile.Name;
      _filteredList.addFile( index, targetSide, targetFile );
    end;
  begin
    if Assigned(copyToRightFiles) then begin
      action( copyToRightFiles, dsRight );
    end else if Assigned(copyToLeftFiles) then begin
      action( copyToLeftFiles, dsLeft );
    end;
  end;

  function processDir: Boolean;
  begin
    Result:= True;
    case rec.action of
      srsCopyToRight:
        if sfCopyToRight in syncFlags then
          Result:= prepareCopyDir;
      srsCopyToLeft:
        if sfCopyToLeft in syncFlags then
          Result:= prepareCopyDir;
    end;
    Inc( index );
  end;

  function doCopyFile(
    var files: TFiles;
    const dirSyncRec: TSyncDirRec;
    const targetSide: TDoubleSide ): Boolean;
  var
    sourceSide: TDoubleSide;
    sourceFS: IFileSource;
    targetFS: IFileSource;
    targetFullPath: String;
  begin
    sourceSide:= otherSide( targetSide );
    sourceFS:= _fileSources[sourceSide];
    targetFS:= _fileSources[targetSide];
    targetFullPath:= ExcludeBackPathDelimiter( _basePaths[targetSide] + dirSyncRec.relPath );

    // 1. create the directory only if it does not exist
    // 2. stop if it cannot be created, CreateDirectory() already falls back
    //    to CopyIn for file sources without direct directory creation
    // 3. update sync rec also
    Result:= TSyncDirsUtil.forceDirectories( dirSyncRec, _filteredList.fullTree, targetSide, targetFS, _basePaths[targetSide] );
    if NOT Result then
      Exit;

    Result:= _fileProcessor.fileProcessorWithUICopyFiles(
       sourceFS,
       targetFS,
       files,
       targetFullPath );
  end;

  function processFiles: Boolean;
  var
    copyToLeftFiles: TFiles;
    copyToRightFiles: TFiles;
    parentDirRec: TSyncDirRec;

    function doProcessFiles: Boolean;
    begin
      Result:= False;

      repeat
        case rec.action of
          srsCopyToRight:
            if sfCopyToRight in syncFlags then
              prepareCopyFile( nil, copyToRightFiles );
          srsCopyToLeft:
            if sfCopyToLeft in syncFlags then
              prepareCopyFile( copyToLeftFiles, nil );
        end;
        index:= index + 1;
        if index < _filteredList.Count then
          rec:= _filteredList.getSyncRec(index);
      until (index = _filteredList.Count) or rec.isDir;

      if copyToLeftFiles.Count > 0 then begin
        if NOT doCopyFile( copyToLeftFiles, parentDirRec, dsLeft ) then
          Exit;
      end;

      if copyToRightFiles.Count > 0 then begin
        if NOT doCopyFile( copyToRightFiles, parentDirRec, dsRight ) then
          Exit;
      end;

      Result:= True;
    end;
  begin
    parentDirRec:= _filteredList.fullTree.findParentDirRec( rec );

    copyToLeftFiles:= TFiles.Create('');
    copyToRightFiles:= TFiles.Create('');

    try
      Result:= doProcessFiles;
    finally
      copyToLeftFiles.Free;
      copyToRightFiles.Free;
    end;
  end;

  function removeFiles: Boolean;
  var
    firstIndex: Integer;
    i: Integer;
    side: TDoubleSide;
    files: TFiles;
  begin
    Result:= True;
    firstIndex:= index;
    repeat
      Inc( index );
    until (index = _filteredList.Count) or _filteredList.getSyncRec(index).isDir;

    for side:= dsLeft to dsRight do begin
      files:= TFiles.Create('');
      try
        for i:= firstIndex to index-1 do
          if isRemoving( _filteredList.getSyncRec(i), side ) then
            files.Add( _filteredList.getSyncRec(i).filesOnSide[side].Clone );
        if files.Count > 0 then
          Result:= _fileProcessor.fileProcessorWithUIDeleteFiles( _fileSources[side], files );
      finally
        files.Free;
      end;
      if NOT Result then
        Exit;
      for i:= firstIndex to index-1 do
        if isRemoving( _filteredList.getSyncRec(i), side ) then
          commitRemove( i, side );
    end;
  end;

  function removeDir: Boolean;
  var
    side: TDoubleSide;
    removed: Boolean;
  begin
    Result:= True;
    for side:= dsLeft to dsRight do begin
      if NOT isRemoving( rec, side ) then
        continue;
      Result:= TSyncDirsUtil.deleteEmptyDirectory( _fileSources[side], _basePaths[side] + rec.relPath, removed );
      if NOT Result then
        Exit;
      if removed then
        commitRemove( index, side );
    end;
  end;

  function deleteAllEmptyDirs( const side: TDoubleSide ): Boolean;
  var
    commonService: TSyncDirsCommonService;
  begin
    commonService:= TSyncDirsCommonService.Create( _callback, _fileProcessor, _filteredList, _fileSources );
    try
      Result:= commonService.deleteAllEmptyDirs( side );
    finally
      commonService.Free;
    end;
  end;

begin
  Result:= _callback.commonCheckRunning;

  index:= 0;
  while Result and (index < _filteredList.Count) do begin
    rec:= _filteredList.getSyncRec(index);
    if rec.isDir then
      Result:= processDir
    else
      Result:= processFiles;
    Result:= Result and _callback.commonCheckRunning;
  end;

  index:= 0;
  while Result and (index < _filteredList.Count) do begin
    if _filteredList.getSyncRec(index).isDir then
      Inc( index )
    else
      Result:= removeFiles and _callback.commonCheckRunning;
  end;

  index:= _filteredList.Count-1;
  while Result and (index >= 0) do begin
    rec:= _filteredList.getSyncRec(index);
    if rec.isDir then
      Result:= removeDir and _callback.commonCheckRunning;
    Dec( index );
  end;

  if Result AND (sfDeleteLeftAllEmptyDirs in syncFlags) then
    Result:= deleteAllEmptyDirs( dsLeft );
  if Result AND (sfDeleteRightAllEmptyDirs in syncFlags) then
    Result:= deleteAllEmptyDirs( dsRight );
end;

{ TSyncDirsCheckContentThread }

procedure TSyncDirsCheckContentThread.Execute;
const
  BUF_LEN = 1024 * 1024;
var
  Buffer1, Buffer2: PByte;
  Statistics: TFileSourceCopyOperationStatistics;
  totalInc: Integer;
  equalInc: Integer;
  notEqualInc: Integer;

  function CompareFiles(const FileName1, FileName2: String; Size: Int64): Boolean;
  var
    DoneBytes, Count: Int64;
    File1, File2: TFileStreamEx;
  begin
    File1 := TFileStreamEx.Create(FileName1, fmOpenRead or fmShareDenyWrite);
    try
      File2 := TFileStreamEx.Create(FileName2, fmOpenRead or fmShareDenyWrite);
      try
        DoneBytes := 0;

        repeat
          if Size - DoneBytes <= BUF_LEN then
            Count := Size - DoneBytes
          else begin
            Count := BUF_LEN;
          end;

          File1.ReadBuffer(Buffer1^, Count);
          File2.ReadBuffer(Buffer2^, Count);

          if (Count <> BUF_LEN) then
            Result := CompareByte(Buffer1^, Buffer2^, Count) = 0
          else begin
            Result := CompareDWord(Buffer1^, Buffer2^, Count div SizeOf(Dword)) = 0;
          end;

          Statistics.DoneBytes += Count;
          DoneBytes := DoneBytes + Count;

          UpdateStatistics(Statistics);

        until NOT _callback.commonCheckRunning or NOT Result or (DoneBytes >= Size);
      finally
        File2.Free;
      end;
    finally
      File1.Free;
    end;
  end;

  procedure initInc;
  var
    isEqualSelected: Boolean = False;
    isUnknowSelected: Boolean = False;
  begin
    totalInc:= 0;
    equalInc:= 0;
    notEqualInc:= 0;

    if NOT (ffDuplicate in _filterFlags) then
      Exit;

    if ffEqual in _filterFlags then
      isEqualSelected:= True;
    if ffUnknown in _filterFlags then
      isUnknowSelected:= True;

    if isEqualSelected and isUnknowSelected then begin
      equalInc:= 1;
      notEqualInc:= -1;
    end else if isEqualSelected then begin
      equalInc:= 1;
      totalInc:= 1;
    end else if isUnknowSelected then begin
      notEqualInc:= -1;
      totalInc:= -1;
    end;
  end;

  procedure doCompareByContent;
  var
    isEqual: Boolean;
    dirIndex, fileIndex: Integer;
    rec: TSyncRec;
  begin
    Statistics.DoneBytes:= 0;
    Statistics.TotalBytes:= 0;
    for dirIndex := 0 to _fullTree.Count - 1 do
    begin
      for fileIndex := 0 to _fullTree.dirItem(dirIndex).fileCount - 1 do
      begin
        rec := _fullTree.getSyncRec(dirIndex, fileIndex);
        if rec.isFile and (rec.state = srsUnknown) then
        begin
          Statistics.TotalBytes+= rec.leftFile.Size;
        end;
      end;
    end;
    UpdateStatistics(Statistics);

    for dirIndex := 0 to _fullTree.Count - 1 do
    begin
      for fileIndex := 0 to _fullTree.dirItem(dirIndex).fileCount - 1 do
      begin
        if NOT _callback.commonCheckRunning then
          Exit;
        rec := _fullTree.getSyncRec(dirIndex, fileIndex);
        if rec.isDir then
          continue;
        if rec.state <> srsUnknown then
          continue;
        try
          isEqual:= CompareFiles(rec.leftFile.FullPath, rec.rightFile.FullPath, rec.leftFile.Size);
          if isEqual then begin
            _callback.onCheckContentThreadCountUpdated( totalInc, equalInc, notEqualInc );
            rec.state := srsEqual;
          end else begin
            if cfAsymmetric in rec.option.flags then
              rec.state := srsCopyToRight
            else
              rec.state := srsNotEq;
          end;
          if rec.action = srsUnknown then
            rec.action := rec.state;
        except
          on E: Exception do
            DCDebug('[SyncDirs::CmpContentThread] ' + E.Message);
        end;
      end;
    end;
  end;

begin
  initInc;
  Synchronize(@_callback.onCheckContentThreadStart);
  Buffer1:= GetMem(BUF_LEN);
  Buffer2:= GetMem(BUF_LEN);
  try
    if (Buffer1 = nil) or (Buffer2 = nil) then
      raise EOutOfMemory.Create(SOutOfMemory);
    doCompareByContent;
    Synchronize(@_callback.onCheckContentThreadReapplyFilter);
  finally
    Synchronize(@_callback.onCheckContentThreadFinish);
    if Assigned(Buffer1) then FreeMem(Buffer1);
    if Assigned(Buffer2) then FreeMem(Buffer2);
  end;
end;

function TSyncDirsCheckContentThread.RetrieveStatistics: TFileSourceCopyOperationStatistics;
begin
  _mutex.Acquire;
  try
    Result := _statistics;
  finally
    _mutex.Release;
  end;
end;

procedure TSyncDirsCheckContentThread.UpdateStatistics(var NewStatistics: TFileSourceCopyOperationStatistics);
begin
  _mutex.Acquire;
  try
    _statistics := NewStatistics;
  finally
    _mutex.Release;
  end;
end;

constructor TSyncDirsCheckContentThread.Create(
  const fullTree: TTwoLevelTree;
  const filterFlags: TFilterFlags;
  const callback: ISyncDirsCheckContentThreadCallback );
begin
  _fullTree:= fullTree;
  _filterFlags:= filterFlags;
  _callback:= callback;
  _mutex:= TCriticalSection.Create;
  inherited Create(False);
end;

destructor TSyncDirsCheckContentThread.Destroy;
begin
  inherited Destroy;
  _mutex.Free;
end;

end.

