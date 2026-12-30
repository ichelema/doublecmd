# Upstream merge, December 2026

## Scope

- Upstream: <https://github.com/doublecmd/doublecmd>, `master` at `76705275e`
  (2026-12-05), 499 commits after the merge base.
- Fork: `master` at `044f51a7f`. Merge base: `46cf2dbb4` (2026-07-25).
- Branch: `sync-upstream`, a real `git merge` of `origin/master`.

ICH-118 to ICH-125 were selective ports, so git still saw every upstream
commit as unmerged: 43 files conflicted (about 165 hunks). From now on git
records `76705275e` as merged and the next synchronization only sees newer
upstream commits. Keep the fork's deviations below small and documented:
each one is a future conflict.

## Consequences of a full merge

Upstream features that the selective ports left out for scope reasons are
now part of the fork, as upstream has them. Among them:

- the `?` marker on tabs whose path is unavailable (`bf9c7598f`), which
  replaces ICH-122's guard-only port;
- SyncDirs: the verify checkbox (`e7236ed9e`), "Copy file properties", "Delete
  all empty directories", multi-level directory creation, the state and
  progress helpers (84 commits after the ICH-119 snapshot);
- the directory selection color (`b6a9d9914`);
- Stash and Mounted roots unified to `/`, `TFileSourceDescriber` tab captions;
- the Hebrew catalog, the "Unthemed pixmaps" removal from the icon theme base
  directories (`8de7f5ecc`), non-blocking file watcher events (`a25659832`).

The three catalog entries that ICH-125 removed for missing features are back
with their translations; `tests/language_regression.lpr` now requires them.

## Intentional deviations from upstream

Check these first on the next merge (`git diff origin/master -- <file>`).

- **Tree File View:** `src/fileviews/utreefileview.pas` (fork only),
  protected and virtual hooks in `ucolumnsfileview.pas` and `ufileview.pas`,
  drop into expanded rows in `ufileviewwithmainctrl.pas`, the action and
  menu entry in `src/fmain.{pas,lfm,lrj}`, `cm_TreeFileView` in
  `src/umaincommands.pas`, two entries in every `language/*.po`,
  `TREEVIEW_PLAN.md`. Added after the merge for WFX (SFTP) tree rows:
  `NeedsReload` and a virtual `CloneSelectedOrActiveFiles` in `ufileview.pas`,
  `cm_View` (`cursor`) and `cm_Edit` rooting the file list at the file own
  directory in `src/umaincommands.pas`, and `tests/treeview_wfx_*`.
  Added with the second merge (below): a virtual `AddWorker` and
  `GetFileListBuilderClass` in `ufileview.pas`, `TFileListBuilderClass` in
  `ufileviewworker.pas`, the tree exclusion in `DoColumnsView`.
- **NonBlocking:** `TBGManager` in `src/uthreadcoordinator.pas` frees its
  threads, and `TfrmMain.FormDestroy` waits for them (`waitForAll`);
  `FileSystemWatcherGuard` in `src/platform/ufilesystemwatcher.pas`.
- **Qt6 combo box:** `src/platform/unix/qt6/uqtwsstdctrls.pas` registers the
  ancestors of `TCustomComboBox` first.
- **Qt6/Wayland:** asynchronous drop in `src/fmain.pas`, no hints in
  `src/foptions.{pas,lfm}`, doubled text in `src/ftreeviewmenu.{pas,lfm}`
  and `src/fileviews/ufileviewheader.pas` (Kvantum), minimum size of the
  copy/move dialog with its options in `src/fcopymovedlg.pas` (Hyprland),
  background of the selected row in `src/udriveslist.pas` (Kvantum), terminal
  splitter without `rsLine` in `src/fmain.{pas,lfm}` (Hyprland).
- **GTK3:** unconditional `XInitThreads` in
  `src/platform/unix/gtk3/interfaces.pas` (ICH-121).
- **Archives:** `FollowLinks` walking `/` in
  `plugins/wcx/zip/src/fparchive/abziptyp.pas` (ICH-118); the archive root
  in WCX and MultiArchive `FileSystemEntryExists`.
- **File sources:** GIO and Windows Shell `FileSystemEntryExists` (missing
  entries, PIDL leak); WFX `FillSingleFile` and `CreateDirectory`; the Stash
  backend (path list, caller-owned files, notifications outside the lock,
  removal of an absent path) and Stash `FileSystemEntryExists`;
  `fs1.Equals(fs2)` in `ufilesourceutil.pas`.
- **Themes and icons:** the bounds-checked ZIP loader in
  `src/udcicontheme.pas`, missing theme defaults in
  `src/platform/uicontheme.pas`, MIME cache version 3 in
  `src/platform/upixmapmanager.pas` (ICH-121).
- **Functional:** `src/udcutils.pas` (search history), `src/synhighlighteryaml.pas`
  (escape at line end), the free-space bar size guard in `src/fmain.pas`.
- **SyncDirs:** `src/usyncdirsmodel.pas`, `src/usyncdirsservice.pas`,
  `src/fsyncdirsdlg.pas`, `ufilesourceutil.pas` directory creation, the list
  operations, `ufindex.pas` and `ufilesourceoperation.pas` (ICH-119, below).
- **Fork only:** `tools/updatelang.lpr`, `tests/*`, `doc/*.md`.

## SyncDirs

Upstream reworked SyncDirs after the ICH-119 snapshot, so its current model,
service and dialog were taken as the base and each ICH-119 requirement was
checked against them. Still needed and re-applied on top of upstream:

- masks and search templates combined with AND (upstream passes every file
  when a template is active);
- complete listings only (`listDirectory` requires `fsorFinished`); a failed
  or cancelled comparison publishes nothing and disables Synchronize;
  overlapping or missing roots are rejected;
- physical child counts independent of masks and selection, no descent
  through directory links, name collisions and duplicates rejected;
- synchronization in three phases (create and copy, delete files, remove
  directories deepest first); any failure stops the following phases;
- directories removed only through a fresh, non-recursive emptiness check,
  also in upstream's new "Delete all empty directories" and popup deletion;
  WCX directory deletion is declined;
- checked directory creation (`CreateDirectoryFromFile`, `CreateDirectory`);
- hierarchy limited to real ancestors and descendants;
- copy support consulted in both directions; WFX and Windows Shell declined;
- both panels reloaded after every operation; the content thread is stopped
  before the dialog frees the tree.

Already handled upstream: directory directions in the confirm dialog
(`d49a5e16a`), asymmetric mode and "only selected" (`fe910aed1`, `eecc80412`).
GIO is used only where the project builds it (Unix without macOS and Haiku).

## Merge corrections

- `src/fileviews/uthumbfileview.pas`: the fork's port of `b6dcb2b6e` and
  upstream's commit were both kept by git; the duplicate method was removed.
- `src/fileviews/ufileview.pas`: git kept the fork's outer condition around
  upstream's delayed-tab guard, which disabled the tab marker; upstream's
  condition restored.
- `src/fileviews/utreefileview.pas`: `TFileListBuilder.MatchesFilter` now
  takes a `TDisplayFile`.
- `src/fileviews/ufileviewwithmainctrl.pas`: dropping into a directory uses
  upstream's `DisplayName` path, and the file's own path only for expanded
  tree rows below the current directory.

## Validation

Linux x86-64, Free Pascal 3.2.2, Lazarus 4.8, Qt6:

- `lcl=qt6 ./build.sh components`, `lcl=qt6 ./build.sh plugins` and
  `lazbuild -B --bm=release --ws=qt6 src/doublecmd.lpi`: no errors,
  199 warnings, none new in the merged files. The `dmhigh.json` and
  `doublecmd.svgz` resource notes are pre-existing (ICH-123).
- The release binary starts offscreen with an empty `--config-dir` and keeps
  running without exceptions.
- Regression programs, each with its own disposable configuration (commands
  in the ICH documents), all passing:
  `filesource_regression`, `archive_regression` (also `--follow-links`),
  `syncdirs_regression` (also with `ICH119_ZIP_PLUGIN`/`ICH119_ZIP_ARCHIVE`),
  `syncdirs_dialog_regression`, `functional_regression`,
  `ui_theme_regression`, `theme_icon_regression` (0 skipped, also
  `--expect-theme=resized`) and `language_regression` (32 catalogs).
- `fileview_saved_path_regression` still fails with "missing path has parent
  entry", the failure ICH-118 recorded as pre-existing on this machine.

Test adaptations:

- `syncdirs_regression.lpr`, `syncdirs_dialog_regression.lpr`: upstream's
  SyncDirs API. One dialog assertion was removed: upstream enables Synchronize
  after every successful comparison, also without rows (`eaf206414`).
- `theme_icon_regression.lpr`: the legacy pixmaps fixture is looked up in
  `/usr/share/pixmaps` directly (`8de7f5ecc`).
- `language_regression.lpr`: the three entries restored by the merge must be
  present.

## Known pre-existing issues

- `language/doublecmd.he.po` and `doublecmd.fr.po` have malformed headers
  upstream (`msgfmt -c`); Double Commander loads them.
- `doublecmd.ko.po` raises `EStringListError` at startup (ICH-125).

## Second merge, 2026-12-30

Upstream `master` at `9fa3c3cb3`, 121 commits after `76705275e`; 74 of them
are the NonBlocking series (steps 1 to 73): directories, drives and plugins
are loaded in background threads. Three files conflicted:

- `src/fileviews/ufileview.pas`: `IsLoadingFileList` is gone upstream
  (`isLoadProcessing`, `isCreateWorkerWorking`); the fork's `NeedsReload` stays.
- `src/fileviews/ufileviewheader.pas`: upstream's `SetURIInNewThread`.
- `src/umaincommands.pas`: upstream's `DoColumnsView`, with the tree exclusion.

### Tree File View and NonBlocking

Git merged `utreefileview.pas` without conflicts, but it was no longer correct:

- `AfterChangePath` can run in a background thread, where the new list is
  loaded before the inherited method returns. The expansion state is now
  cleared first, in the GUI thread.
- Expanded WFX directories were listed in the GUI thread. The FTP plugin holds
  `ListLock` while it connects and waits for the GUI thread (log window,
  password), so expanding a row while another panel was connecting could
  deadlock. They are now listed by a `TBGTask`, and on a reload by the worker
  that loads the file list (`TTreeFileListBuilder`), so the tree still changes
  in one step. The local file system is still expanded at once.
- Watches of expanded directories were not removed when the view had already
  switched to another file source, such as an archive.

### Upstream defects fixed here

None of them is reported upstream yet.

- **Thread leak:** `TBGManager` never freed its `TBGThread` objects. A task
  started from a background thread runs there, and its own thread stayed
  suspended forever: one more thread for every `..`.
- **Crash at startup on X11** (`c9481932c`): `uQtWSStdCtrls` registered
  `TCustomComboBox` before `TControl` and `TWinControl`. LCL gives an
  unregistered ancestor the VMT buffer of its parent and overflows it when the
  ancestor is registered later: "corrupted size vs. prev_size" at every start.
  Under Wayland `uQtWSControls` registers both first, which hides the defect.
- **Closing while a panel is loading:** the main form destroyed the views while
  a background task was using them: "FileView is destroyed while loading file
  list!" (exit code 217), or a deadlock with the task waiting for the GUI
  thread. The main form now waits for the tasks, running their callbacks.
- **Directory watcher race:** `TFileSystemWatcher` keeps a single unguarded
  instance, created with the first watch and destroyed with the last one. Two
  panels loading at the same time could wait forever for the thread of an
  instance the other one had just created. The class methods are now guarded
  (`filesource_regression` changes watches from two threads).

### Validation

Linux x86-64, Free Pascal 3.2.4, Lazarus 4.8, Qt 6.12.1, commands as above.
All regression programs pass, except the known `fileview_saved_path_regression`.
`treeview_wfx_regression` now also covers lists loaded in threads (slow
directory, reload, change of directory, leaked threads) and fails with the
previous `utreefileview.pas`.

The regression programs do not include `doublecmd.lpr` and missed the startup
crash: run the release binary too. It was driven with `xdotool` under Xvfb
(change of directory in both panels, tree view, reload), closed during a
listing of the test plugin with a longer `SlowDelay`, and started and closed
210 times. Not covered: a real SFTP server and native Wayland.

`SetActiveFile(String)` is now `SetActiveFilename`: two tests were adapted.
