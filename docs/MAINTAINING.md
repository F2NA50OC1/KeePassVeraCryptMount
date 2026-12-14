# Maintaining KeePassVeraCryptMount

For whoever looks after this plugin next. It explains how the plugin is put together, which
rules keep old entries working and the password safe, and what to check when KeePass or
VeraCrypt changes. Each source file starts with a header that covers its own details (what it
does, why, its history). This document is the overview.

State described here: version 2.0.1, checked against KeePass 2.62 and VeraCrypt 1.26.31.

---

## 1. What happens when the user clicks "Mount volume"

```
KeePassVeraCryptMountExt       menu item / Ctrl+M -> (optional) VeraCryptMountForm -> save
        |
MountController.Mount          1. VeraCrypt program present?           PluginOptions, VeraCryptInfo
        |                      2. read the entry's settings             MountSettings (EntryStrings)
        |                      3. paths -> absolute, files exist        PathResolver
        |                      4. argument list, version checks         VeraCryptArguments, KdfAlgorithms
        |                      5. start VeraCrypt (no shell)            CommandLine (quoting)
        v
PendingAutoType                timer every 150 ms, KeePass stays responsive
        |                      PasswordWindowProbe: is VeraCrypt's password window in front and ready?
        |                      ready on 2-3 checks in a row -> type ONCE, else give up (nothing typed)
        v
KeePass AutoType.PerformIntoCurrentWindow(entry, database, sequence)
                               FilterSend event: last check (PendingAutoType.OnFilterSend)
                               TypingSafeguards: KeePass checks the window before every key
```

The password stays off the command line. `MountController` decides whether to request
Auto-Type separately from building the launch arguments. With it disabled, the user
enters the password. See [Windows launch order](SECURITY-REVIEW.md#why-the-launch-order-mattered).

## 2. Source files

| File | Responsibility |
|---|---|
| `KeePassVeraCryptMountExt.cs` | Plugin class KeePass loads: menus, Ctrl+M, dialogs, saving entries, `UpdateUrl` of the update-check build. |
| `MountController.cs` | One mount: checks, starting VeraCrypt, handing over to Auto-Type. |
| `PendingAutoType.cs` | Waiting for the password window and typing once. Its header lists the checks before and during typing. |
| `PasswordWindowProbe.cs` | Recognises VeraCrypt's password window (Windows: Win32 API, Linux: xdotool). |
| `TypingSafeguards.cs` | KeePass options switched on only while typing, restored afterwards (also after a crash). |
| `NativeMethods.cs` | Windows API declarations. |
| `VeraCryptArguments.cs` | The validated argument list (Windows `/...`, Linux `--...`). |
| `KdfAlgorithms.cs` | The PRF / KDF list: stored value, display name, VeraCrypt argument. |
| `CommandLine.cs` | Quoting an argument list for Windows or Mono. |
| `PathResolver.cs` | Placeholders, relative paths, existence checks. |
| `MountSettings.cs` / `EntryStrings.cs` | The settings stored in the entry, and their field names. |
| `PluginOptions.cs` | Global settings in KeePass.config.xml. |
| `VeraCryptInfo.cs` | Finding VeraCrypt and reading its version. |
| `VeraCryptMountForm*.cs`, `VeraCryptOptionsForm*.cs` | The two dialogs. |
| `MountMenuItemState.cs`, `LogicalDriveLetters.cs`, `Platform.cs`, `Resources.cs`, `LanguageTexts.cs` | Helpers, KeePass' button icons, texts. |
| `tests/KeePassVeraCryptMount.Tests` | Logic tests (no KeePass window needed). |
| `tests/e2e` | End-to-end tests with the real KeePass and a fake VeraCrypt (Linux and Wine). |
| `tools/plgx.py`, `tools/apply-headers.py` | PLGX inspection; license header / encoding of the sources. |
| `version-info.txt` (repository root) | Name and version KeePass reads for the update-check build ([section 5](#two-builds-from-one-source)). |

## 3. Rules that must not be broken

**Compatibility (entries and settings of existing users)**

* Entry field names in `EntryStrings.cs` and their value formats (see `MountSettings.cs`) are the
  same as in 1.0.x. Never rename a field or change a format; a new setting gets a new field.
* KDF values stored in entries (`KdfAlgorithms.StoredValue`) never change; new ones are added.
* Global option keys in `PluginOptions.cs` stay the same.
* Assembly name, namespace and class name `KeePassVeraCryptMount.KeePassVeraCryptMountExt`
  (KeePass finds the plugin by these names).
* The entry's own Auto-Type settings are read, never changed by the plugin.

**Security**

* Never pass the password on VeraCrypt's command line (`/p`, `--password`): other programs can
  read command lines.
* Keep `/q background` on Windows and `--background-task` on Linux and macOS.
  Never pass a desktop override. It can affect later manual prompts in the same process.
* Expand only path placeholders and environment variables in paths
  (`MountController.ExpandPlaceholders`), never field references such as `{PASSWORD}`.
* Every value that goes to VeraCrypt is validated in `VeraCryptArguments` / `PathResolver`, and
  quoted by `CommandLine`. No shell is used.
* Check the launched process and focus on consecutive polls and again at `FilterSend`.
  Attempt Auto-Type once. Stop on a failed check. A focus change between a successful
  check and key delivery can send input to another window. Record any such failure.
* Every temporary change to the user's KeePass settings is undone (`TypingSafeguards`).

**Simplicity and neutrality**

* The plugin offers the mount options of 1.0.x plus the current KDF list. Rarely used VeraCrypt
  options were left out on purpose: each one is another way to misconfigure a mount.
* The standard build supplies no update address to KeePass; only the update-check build
  compiles the public repository address into the plugin (both PLGX packages contain the
  shared source). Neither build opens web pages or generates or sends an installation
  identifier.
* The assembly GUID is derived from the project name
  (`uuid5(NAMESPACE_DNS, "KeePassVeraCryptMount")`), the solution's project GUIDs likewise.
  The DLL is built deterministically (no time stamps, no paths). In the `.plgx`, `tools/build.sh`
  removes the creation time KeePass writes. KeePass gives every package a new file ID, which must
  stay unique per build because KeePass names its compiled-plugin cache after it (a fixed ID
  would make KeePass keep running an old cached version after an update). KeePass also stores
  the files in directory order and compresses them with the runtime's GZip, so packages built
  on other systems can differ in file order and compressed bytes; the files inside are identical.
  The ZIP of the update-check build stores a fixed date for every file.

## 4. Build constraints

* **C# 5 and .NET Framework 4.0.** KeePass on Windows compiles a `.plgx` with the C# 5 compiler
  of the .NET Framework. `LangVersion` 5 in the project makes `dotnet build` refuse newer syntax.
* **Every file listed explicitly** in `KeePassVeraCryptMount.csproj` (Compile items, no
  wildcards). KeePass' PLGX loader reads only the explicit Compile, EmbeddedResource and
  Reference items and `AssemblyName`.
* **Nothing outside the plugin folder.** KeePass 2.62 refuses a PLGX that contains paths like
  `..\..\License.txt`; that broke 1.0.7. `tools/build.sh` packs the PLGX with KeePass itself
  (`--plgx-create`) from a clean copy and fails if a stored path leaves the folder.
* **No .resx files, no icon or images of its own.** Menu items and banners show no icon, and
  `SmallIcon` is not overridden (KeePass' Plugins dialog then shows its standard plugin icon).
  The few button icons are KeePass' own, taken from KeePass at run time (`Resources.cs`); the
  project has no embedded resources.
* **UTF-8 with BOM, CRLF** for all `.cs` files, and the license header at the top:
  `python3 tools/apply-headers.py` fixes both; `tools/build.sh` checks it. `.gitattributes` keeps CRLF
  in every checkout. New file: start it with the line `// @@LICENSE@@` and run the script.
* **Minimum KeePass 2.36** (first version with `Integration.AutoTypeAbortOnWindows`, used by
  `TypingSafeguards`). `tools/build.sh` writes it into the PLGX (`PLGX_MIN_KEEPASS`).
* **Deterministic DLL**. Keep the source, compiler, SDK and references identical when
  comparing checksums. A PLGX is compared by the files inside it (see section 3).
  With .NET SDK 8.0.134 and KeePass 2.62, `tools/build.sh` reproduces the 2.0.0 and 2.0.1
  release DLLs byte for byte.

## 5. Build and test

Install the .NET 8 SDK. Verify the [KeePass portable ZIP](https://keepass.info/integrity.html)
and extract KeePass 2.62 so that `lib/KeePass/KeePass.exe` exists. Run the commands
from the repository root. Release DLLs use SDK 8.0.134.

### Windows DLL builds

In PowerShell, set `$project` and run either build command or both in sequence.
The standard build is the default when `UpdateCheck` is omitted.

```powershell
$project = "src/KeePassVeraCryptMount/KeePassVeraCryptMount.csproj"
dotnet build $project -c Release --no-incremental -p:UpdateCheck=false -o build/windows/standard
dotnet build $project -c Release --no-incremental -p:UpdateCheck=true -o build/windows/update-check
```

Each folder contains a separate `KeePassVeraCryptMount.dll`. Copy only the selected
DLL to the KeePass `Plugins` folder. For PLGX files and release checksums, use the
Linux build below.

### Linux release build

Install Mono and Python 3. Building the PLGX with KeePass 2.62 needs no display.
The script replaces `dist/` and produces both configurations in one run.

```bash
python3 tools/apply-headers.py --check
bash tools/build.sh
(cd dist && sha256sum -c SHA256SUMS.txt)
(cd dist/update-check && sha256sum -c SHA256SUMS.txt)
```

The public `dist/SHA256SUMS.txt` covers the standard DLL, standard PLGX and
update-check ZIP. The ZIP includes its own `SHA256SUMS.txt` for the two plugin files
inside. To check downloaded files, place the three downloads and public checksum file
together, then extract the ZIP into a **separate** folder. Run `sha256sum -c SHA256SUMS.txt`
in each folder. Extracting over the standard files replaces them.

### Tests

The MSBuild property selects the plugin to compile. The test argument independently
selects the expected behavior. Both the address and the description in **Tools → Plugins**
must match. The test executable defaults to `standard` when called without arguments.

```bash
tests=tests/KeePassVeraCryptMount.Tests/KeePassVeraCryptMount.Tests.csproj
runner=build/bin/KeePassVeraCryptMount.Tests/Release/KeePassVeraCryptMount.Tests.exe
dotnet build "$tests" -c Release --no-incremental -p:UpdateCheck=false
mono "$runner" standard
dotnet build "$tests" -c Release --no-incremental -p:UpdateCheck=true
mono "$runner" update-check
bash tests/e2e/test_runner.sh
```

Follow the [GUI setup](../tests/e2e/README.md) to build the fake Windows executable and
run `bash tests/e2e/run_all_e2e.sh` (standard build), then
`DIST=$PWD/dist/update-check bash tests/e2e/run_all_e2e.sh`. Every case must print exactly
one `RESULT: PASS` and exit 0. A failed or incomplete run exits nonzero. Preserve failures
even if a later run passes.

### Two builds from one source

The symbol `UPDATE_CHECK` selects the update-check build: `UpdateUrl` in
`KeePassVeraCryptMountExt.cs` and the description in `Properties/AssemblyInfo.cs`.
Everything else is shared. `-p:UpdateCheck=true` adds the symbol to the DLL's other
compiler symbols. KeePass ignores MSBuild properties when it compiles a PLGX, so
`tools/build.sh` puts `#define UPDATE_CHECK` at the top of every C# file of the
update-check PLGX, the same scope as for the DLL. The spelling of a directive and new
files therefore make no difference. The standard PLGX contains the unchanged source. The
symbol name appears in the project file, `tools/build.sh` and the sources; a rename
covers all three.

KeePass identifies the plugin in `version-info.txt` by `AssemblyTitle` and compares the
version with `AssemblyFileVersion`. The file has exactly three lines, for 2.0.1:

```text
:
KeePassVeraCryptMount:2.0.1
:
```

Save the file as UTF-8 without a BOM. The build stops if it does not match
`AssemblyInfo.cs`, or if the update address is missing from the update-check DLL
or present in the standard DLL. A fork that publishes an update-check build must
change the fixed HTTPS address in `KeePassVeraCryptMountExt.cs` and its expected
value in the logic test. The path must point to the public version file on `main`.

### Source line endings

The repository stores C# files with a UTF-8 BOM and LF. Normal Git checkout applies
`.gitattributes` and produces CRLF. The build checks the working files. To restore their
format run `python3 tools/apply-headers.py`, then repeat the check.

* **Using Git locally**. Keep CRLF in the working tree. Git normalizes C# files on add.
* **Using GitHub's upload page**. Upload only the changed source, documentation, test and
  build files, with LF endings and the C# BOM preserved. The [browser upload](https://docs.github.com/en/repositories/working-with-files/managing-files/adding-a-file-to-a-repository)
  ignores `.gitattributes`. Keep `dist/` for release assets. Check a fresh clone afterward.

### Compatibility checks

Compile both configurations against the minimum supported KeePass version, 2.36.

```
project=src/KeePassVeraCryptMount/KeePassVeraCryptMount.csproj
dotnet build "$project" -c Release --no-incremental -p:KeePassExe=/path/to/2.36/KeePass.exe -p:UpdateCheck=false
dotnet build "$project" -c Release --no-incremental -p:KeePassExe=/path/to/2.36/KeePass.exe -p:UpdateCheck=true
```

What the tests cover:

* Logic tests: quoting round trips (also 3000 random strings), argument lists, injection
  attempts, reading 1.0.7 entries, PIM, drive letters, paths, KDF list against VeraCrypt's names,
  Argon2 version check, label rules, that `/secureDesktop` is not passed, timeout limits, the title
  filter, the expected update address and the plugin description.
* The GUI tests use real KeePass and a fake VeraCrypt. They check the submitted test
  password, missing prompts, PIN and PIM fields, disabled Auto-Type and focus changes.
  The receiver must demonstrate it can record a space. A passing run covers only
  the timings tested.
* The [Windows test](#windows-launch-order-test) checks two volumes with the real driver.

## 6. Release checklist

1. Version: `Properties/AssemblyInfo.cs` (AssemblyVersion and AssemblyFileVersion),
   `version-info.txt`, `docs/CHANGELOG.md`, `README.md` (also the ZIP name),
   `docs/SECURITY.md` (supported versions).
2. A line under HISTORY in the header of every changed source file, with the month.
3. Run section 5 for both builds, including the runner checks, GUI suite and minimum API
   compile. Verify the checksums and the contents of both PLGX files. Record the exact SDK
   and KeePass versions.
4. Complete the Windows x64 test below. Also try key files, Argon2, a failed mount and
   an already mounted volume. Test a focus switch using disposable input. Treat any input
   reaching the wrong window or field as a failure.
5. Verify that Linux and macOS retain `--background-task`. Check the tray and the user's
   automatic dismount rules where supported.
6. Prepare the four release files in `dist/`. Upload the source, including
   `version-info.txt`, to `main` and publish the release right after: KeePass installations
   with the update-check build report the new version as soon as the file on `main`
   changes (a tag alone does not change it). Tag the uploaded commit `v<version>` and attach
   `KeePassVeraCryptMount.dll`, `KeePassVeraCryptMount.plgx`,
   `KeePassVeraCryptMount-<version>-update-check.zip` and `SHA256SUMS.txt`. Keep binaries out
   of the source tree.
7. In a disposable KeePass profile with the update-check build, **Help → Check for Updates**
   shows "Up to date" for the plugin (GitHub can serve the previous file for a few minutes).
   With the standard build, the plugin's status is "Unknown".

### Windows launch order test

Use a disposable database and two non-system test volumes A and B with different passwords.
Enable Secure Desktop and the VeraCrypt background task. Make sure B actually prompts
without using cached credentials. Record the prompt and saved PRF/KDF on a manual mount
of B, then cancel. Save work, dismount test volumes and fully exit VeraCrypt between cases.

| Start state | Test | Expected result |
|---|---|---|
| KeePass first | With VeraCrypt closed, mount A from KeePass with Auto-Type. Then open the tray icon and mount B manually. | A prompts on the regular desktop and receives one Auto-Type attempt. B uses Secure Desktop. Check the actual prompt before entering anything. |
| VeraCrypt first | Start VeraCrypt normally and mount B. Leave the tray icon running. Mount A from KeePass, then dismount B and request B again manually. | The original tray instance remains. A uses the regular desktop. Both manual prompts for B use Secure Desktop. |
| Manual typing in the plugin | Uncheck Auto-Type for A and launch it from KeePass. Cancel, then open B from VeraCrypt. | KeePass types nothing. The plugin prompt normally uses the regular desktop. B still follows the saved preference. |
| Secure Desktop disabled | Repeat the two launch orders with the preference off. | Manual prompts stay on the regular desktop. The plugin does not force either setting. |
| Background task disabled | Start clean with the task disabled. Mount A from KeePass. | VeraCrypt can exit with A still mounted. Dismount A manually. Do not depend on hotkeys or automatic dismount in this state. |

First test with A's PIM blank, PRF/KDF on Autodetection and Beep off. Repeat with distinct
test values. In the KeePass-first case, the same process can retain these options.
When VeraCrypt starts first, B should match the recorded baseline. Check the configured
lock or idle rule with the tray icon present. Restore the original preferences afterward.

## 7. When VeraCrypt changes

Get the source (`git clone https://github.com/veracrypt/VeraCrypt`, check out the release tag)
and check:

| What | Where in VeraCrypt | Where in the plugin |
|---|---|---|
| Windows options `/q /v /k /letter /m /pim /hash /explore /beep /tc` | `src/Mount/Mount.c`, `ExtractCommandLine` (search `OptionPkcs5`, `OptionMountOption`, `OptionSecureDesktop`) | `VeraCryptArguments.BuildWindows` |
| `/q` does not load VeraCrypt's preferences; defaults then (no Secure Desktop, preserve timestamps) | `Mount.c`: `OptionQuit` sets `UsePreferences = FALSE`; defaults in `WM_INITDIALOG` | the plugin passes every option it needs explicitly |
| Which desktop the password window uses | `Mount.c` `WM_INITDIALOG`: with `/q`, `bUseSecureDesktop = FALSE` until `LoadSettings` after the mount; `src/Common/Dlgcode.c`, `SecureDesktopDialogBoxParam` | the plugin passes no `/secureDesktop` (it would stay set for the life of the process) |
| Linux options `--background-task --mount-options --pim --hash --slot --keyfiles --explore --truecrypt` | `src/Main/CommandLineInterface.cpp` | `VeraCryptArguments.BuildUnix` |
| KDF names on the command line | Windows: `case OptionPkcs5` + `HashGetIdByName` (`src/Common/Crypto.c`); Linux: `FindKdfAlgorithm` | `KdfAlgorithms` (and `MinimumWindowsVersion`) |
| KDF names and order in VeraCrypt's list | `get_pkcs5_prf_name` (`src/Common/Pkcs5.c`), ids in `src/Common/Crypto.h` | `KdfAlgorithms.All`, test `KdfListMatchesVeraCrypt` |
| Password window | `IDD_PASSWORD_DLG` in `src/Mount/Mount.rc`: EDIT `IDC_PASSWORD` (1035, `src/Mount/Resource.h`) and COMBOBOX `IDC_PKCS5_PRF_ID` (5127, `src/Common/Resource.h`); `PasswordDlgProc` puts the focus into the password field | `WindowsProbe.PasswordFieldId`, `KdfListId` (requires password field focus before starting); the same IDs in `tests/e2e/fakevc.rc` |
| Token PIN window | `IDD_TOKEN_PASSWORD` in `src/Common/Common.rc`: EDIT only | must stay unrecognised |
| Label length (1-32), PIM maximum (2147468) | `Mount.c` (`label=`), `MAX_PIM_VALUE` | `VeraCryptArguments.MaxLabelLength`, `MountSettings.MaxPim` |
| Removed features | release notes | `VeraCryptArguments` version checks, `KdfChoice.RemovedInVeraCrypt126` |

If VeraCrypt changes these control IDs or removes the KDF list, Auto-Type stops working (safely:
nothing is typed, and the plugin says it could not confirm the window). Then adjust `WindowsProbe`
and `tests/e2e/fakevc.rc`, and make sure the plugin still ignores message boxes, the token PIN
window and the PIM field.

## 8. When KeePass changes

| What | Where in KeePass' source | Used by |
|---|---|---|
| PLGX rules (paths, project items, compiler) | `Plugins/PlgxPlugin.cs`, `Plugins/PlgxCsprojLoader.cs` | build, `.csproj` |
| `AutoType.PerformIntoCurrentWindow(entry, db, sequence)`, `AutoType.FilterSend`, `AutoTypeEventArgs.Sequence` | `Util/AutoType.cs` | `PendingAutoType` |
| Checks before every key (`AutoTypeCancelOnWindowChange`, `AutoTypeAbortOnWindows`) | `Util/SendInputExt/SiEngineStd.cs`, `ValidateState` | `TypingSafeguards` |
| Plugins unloaded before the configuration is saved | `Forms/MainForm_Functions.cs`, `CleanUpEx` | `KeePassVeraCryptMountExt.Terminate` |
| Icon names `B16x16_Folder_Yellow_Open`, `B16x16_Reload_Page`, `B16x16_XMag` | `Properties/Resources.resx` | `Resources` (missing icon: text on the button) |
| Placeholders `SprCompileFlags.Paths`, `EnvVars` | `Util/Spr/SprEngine.cs` | `MountController.ExpandPlaceholders` |
| Update check: plugin name and version, version file format | `Util/UpdateCheckEx.cs`, `Plugins/PluginInfo.cs` | `UpdateUrl`, `version-info.txt` |

After a KeePass update: `KEEPASS_DIR=/path/to/new/KeePass bash tools/build.sh`, run the logic and
end-to-end tests with the new version (`KPSRC=/path/to/new/KeePass` for the e2e scripts).

## 9. Known limitations

* **Focus changes** can redirect a key after KeePass checks the foreground window.
  Review [the remaining risks](SECURITY-REVIEW.md#remaining-risks).
* **Linux** cannot tell which control of a window has the focus (X11), so the Linux check is
  "the active, focused window belongs to the VeraCrypt process". Wayland: only through XWayland
  (`GDK_BACKEND=x11` is set for VeraCrypt); not tested on Wayland.
* **VeraCrypt's Secure Desktop** is not used for mounts started by the plugin: VeraCrypt started
  with `/q` loads its preferences only after the mount (as in 1.0.x), with or without Auto-Type.
  No `/secureDesktop` option is passed; 2.0.0's `/secureDesktop n` stayed set for later mounts.
* **Options stay set**: the VeraCrypt started by the plugin can stay in the tray (as in 1.0.x)
  and keeps the mount's PIM, PRF/KDF and beep options for mounts started from it later.
* **VeraCrypt run as administrator**: Windows blocks keystrokes from a normal program into it;
  the plugin types nothing and says so in the status bar.
* **The PIM** is passed on VeraCrypt's command line (as in 1.0.x); the dialog's tool tip says so.
* **Update check** (update-check build only): the version file is not signed, and GitHub
  sees each request (see the [review](SECURITY-REVIEW.md#update-check-build)).
* **English only**, like 1.0.x.

## 10. History

* 2010-2013: KeePassTrueCryptMount by Patrick Schaller.
* 2015-2017: KeePassVeraCryptMount 1.0.0-1.0.7 by Frédéric Bourqui.
* 2026: 2.0.0. 1.0.7 no longer loaded in KeePass 2.62 (PLGX path validation). The plugin was
  modernised, given a neutral look, and reviewed for security and reliability; findings
  and fixes are in `docs/SECURITY-REVIEW.md`, user-visible changes in `docs/CHANGELOG.md`.
* 2026-12: 2.0.1. `/secureDesktop n` removed; the launch arguments are those of 1.0.7 again
  (`docs/SECURITY-REVIEW.md` U1). An optional update-check build from the same source.
