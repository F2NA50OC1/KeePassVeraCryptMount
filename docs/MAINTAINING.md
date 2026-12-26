# Maintainer guide

How the plugin works, which rules protect existing entries and passwords, and how to build, test and
release it. The comment at the top of each source file covers the details of that file.

Checked with KeePass 2.62 and VeraCrypt 1.26.31.

## 1. What happens at "Mount volume"

```
KeePassVeraCryptMountExt       menu item or Ctrl+M -> (optional) VeraCryptMountForm -> save
        |
MountController.Mount          1. VeraCrypt program present?           PluginOptions, VeraCryptInfo
        |                      2. read the entry's settings            MountSettings, EntryStrings
        |                      3. absolute paths, files exist          PathResolver
        |                      4. argument list, version checks        VeraCryptArguments, KdfAlgorithms
        |                      5. start VeraCrypt                      CommandLine (quoting)
        v
PendingAutoType                timer every 150 ms, KeePass stays usable
        |                      PasswordWindowProbe: is VeraCrypt's password window in front and ready?
        |                      ready on 2-3 checks in a row -> type once, otherwise type nothing
        v
KeePass AutoType.PerformIntoCurrentWindow(entry, database, sequence)
                               FilterSend event: last check (PendingAutoType.OnFilterSend)
                               TypingSafeguards: KeePass checks the window before every key
```

Auto-Type does not change the arguments. If it is off for the entry, the flow ends after step 5.

## 2. Files

| File | Content |
|---|---|
| `KeePassVeraCryptMountExt.cs` | Plugin class that KeePass loads: menus, Ctrl+M, dialogs, saving entries, `UpdateUrl` of the update-check build |
| `MountController.cs` | One mount: checks, start of VeraCrypt, handover to Auto-Type |
| `PendingAutoType.cs` | Waits for the password window and types once |
| `PasswordWindowProbe.cs`, `NativeMethods.cs` | Recognize VeraCrypt's password window (Windows: control IDs, Linux: title, through `xdotool`) |
| `TypingSafeguards.cs` | KeePass options that are switched on only while typing |
| `VeraCryptArguments.cs`, `KdfAlgorithms.cs`, `CommandLine.cs` | Argument list, PRF / KDF list, quoting |
| `PathResolver.cs` | Placeholders, relative paths, existence checks |
| `MountSettings.cs`, `EntryStrings.cs` | Settings stored in the entry, and their field names |
| `PluginOptions.cs` | Plugin options in `KeePass.config.xml` |
| `VeraCryptInfo.cs` | Finds VeraCrypt and reads its version |
| `VeraCryptMountForm*.cs`, `VeraCryptOptionsForm*.cs` | The two dialogs |
| `Platform.cs` | Windows or Linux; size of the dialogs on Linux |
| `MountMenuItemState.cs`, `LogicalDriveLetters.cs`, `Resources.cs`, `LanguageTexts.cs` | Helpers, button icons, texts |
| `tests/KeePassVeraCryptMount.Tests` | Logic tests |
| `tests/e2e` | GUI tests with the real KeePass and a fake VeraCrypt |
| `tools/build.sh` | Release build |
| `tools/plgx.py`, `tools/apply-headers.py` | Lists the content of a PLGX; checks license header and encoding of the sources |
| `version-info.txt` | Name and version that KeePass reads for the update-check build |
| `global.json` | .NET SDK version of all builds |

## 3. Rules

### Compatibility

* Never rename an entry field (`EntryStrings.cs`), a stored KDF value (`KdfAlgorithms.StoredValue`) or
  a plugin option (`PluginOptions.cs`), and never change its format. A new setting gets a new name.
* KeePass finds the plugin by its names: assembly and namespace `KeePassVeraCryptMount`, class
  `KeePassVeraCryptMountExt`.
* Read the entry's Auto-Type settings, but never change them.

### Security

* Never pass the password on VeraCrypt's command line (`/p`, `--password`). Other programs can read
  command lines.
* Expand only path placeholders and environment variables, never field references such as
  `{PASSWORD}`.
* Check and quote every value that goes to VeraCrypt. Use no shell.
* Keep `/q background` on Windows and `--background-task` on Linux and macOS. Pass no
  `/secureDesktop`: it stays set for later mounts.
* Start typing only in VeraCrypt's password window, after checks in a row and again at `FilterSend`,
  and only with a known window title, which KeePass then checks before every key.
* Type once per mount. Stop at a failed check.
* Enter the password only through KeePass Auto-Type, not directly into VeraCrypt's field (for example
  with `WM_SETTEXT`). The entry's sequence and two-channel obfuscation work only with Auto-Type.
* Undo every temporary change to the user's KeePass settings (`TypingSafeguards`).

### Scope

* The plugin offers the mount options of 1.0.x and the current KDF list. Each further option is
  another way to misconfigure a mount.
* Only the update-check build contains an active update address. Neither build opens web pages or
  sends an identifier.

### Reproducible files

* The DLL is deterministic, without time or path. The GUIDs of the project are derived from names
  (`uuid5(NAMESPACE_DNS, "KeePassVeraCryptMount")` for the assembly).
* `tools/build.sh` removes the creation time from the PLGX and gives the files in the ZIP a fixed
  date.
* KeePass gives every PLGX a new ID. Do not replace it with a fixed one: KeePass names its cache of
  compiled plugins after this ID and would keep running an old version.
* Links in `docs/SECURITY.md` start with a slash (`/docs/CHANGELOG.md`). GitHub also shows this file
  on its Security page and resolves other links there from the top folder.

## 4. Build constraints

* **C# 5 and .NET Framework 4.0.** On Windows, KeePass compiles a PLGX with the C# 5 compiler of the
  .NET Framework. `LangVersion` 5 makes `dotnet build` refuse newer syntax.
* **Every source file is listed** in `KeePassVeraCryptMount.csproj`, without wildcards. KeePass reads
  only the Compile, EmbeddedResource and Reference items and `AssemblyName`.
* **No paths outside the plugin folder.** KeePass 2.62 refuses such a PLGX. `tools/build.sh` checks it.
* **No `.resx` files and no images.** The button icons are KeePass' own (`Resources.cs`).
* **UTF-8 with BOM, CRLF and the license header** in all `.cs` files. `python3 tools/apply-headers.py`
  adds what is missing, `--check` only reports it. `.gitattributes` keeps CRLF in every checkout.
* **KeePass 2.36 or newer**, the first version with `AutoTypeAbortOnWindows` (`TypingSafeguards`).
  `tools/build.sh` writes it into the PLGX.
* **Fixed .NET SDK version.** With KeePass 2.62, `tools/build.sh` reproduces the release DLLs byte for
  byte with SDK 10.0.116 for 2.0.2 and SDK 8.0.134 for 2.0.0 and 2.0.1. A PLGX is compared by the
  files inside it (`python3 tools/plgx.py list FILE.plgx`); their order and compression can differ.

## 5. Build and test

Install .NET SDK 10.0.116. `global.json` fixes this version, and `dotnet` stops with a message if it is
missing. The [dotnet-install script](https://learn.microsoft.com/dotnet/core/tools/dotnet-install-script)
installs an exact version next to others (`--version 10.0.116`).

[Verify](https://keepass.info/integrity.html) the portable ZIP of KeePass 2.62 and extract it so that
`lib/KeePass/KeePass.exe` exists. Run all commands from the repository root.

### Release build (Linux)

Needs Mono and Python 3, but no display. The script replaces `dist/`.

```bash
bash tools/build.sh
(cd dist && sha256sum -c SHA256SUMS.txt)
(cd dist/update-check && sha256sum -c SHA256SUMS.txt)
```

`dist/SHA256SUMS.txt` covers the standard DLL, the standard PLGX and the ZIP of the update-check build.
The ZIP contains its own list for the two files inside. Extract it into a separate folder, because the
files have the same names.

### DLL on Windows

```powershell
$project = "src/KeePassVeraCryptMount/KeePassVeraCryptMount.csproj"
dotnet build $project -c Release --no-incremental -p:UpdateCheck=false -o build/windows/standard
dotnet build $project -c Release --no-incremental -p:UpdateCheck=true -o build/windows/update-check
```

### Tests

The argument of the test program names the expected build, so that a swapped DLL fails.

```bash
tests=tests/KeePassVeraCryptMount.Tests/KeePassVeraCryptMount.Tests.csproj
runner=build/bin/KeePassVeraCryptMount.Tests/Release/KeePassVeraCryptMount.Tests.exe
dotnet build "$tests" -c Release --no-incremental -p:UpdateCheck=false
mono "$runner" standard
dotnet build "$tests" -c Release --no-incremental -p:UpdateCheck=true
mono "$runner" update-check
bash tests/e2e/test_runner.sh
```

Then run the [GUI tests](../tests/e2e/README.md) for both builds. Each case must print exactly one
`RESULT: PASS` and end with status 0. Two failures have a known cause in KeePass and do not block a
release:
[KeePass did not open the test database](../tests/e2e/README.md#keepass-did-not-open-the-test-database)
and [a stray character in `stealrand`](../tests/e2e/README.md#a-stray-character-in-stealrand).

Compile both builds against the oldest supported KeePass, too:

```bash
project=src/KeePassVeraCryptMount/KeePassVeraCryptMount.csproj
dotnet build "$project" -c Release --no-incremental -p:KeePassExe=/path/to/2.36/KeePass.exe -p:UpdateCheck=false
dotnet build "$project" -c Release --no-incremental -p:KeePassExe=/path/to/2.36/KeePass.exe -p:UpdateCheck=true
```

### Two builds from one source

The symbol `UPDATE_CHECK` selects the update-check build: `UpdateUrl` in `KeePassVeraCryptMountExt.cs`
and the description in `AssemblyInfo.cs`. `-p:UpdateCheck=true` sets it for the DLL. KeePass ignores
MSBuild properties, so `tools/build.sh` puts `#define UPDATE_CHECK` at the top of every C# file in the
update-check PLGX. The standard PLGX contains the unchanged source.

KeePass finds the plugin in `version-info.txt` by `AssemblyTitle` and compares the version with
`AssemblyFileVersion`. The file is UTF-8 without BOM and has exactly three lines, for 2.0.2:

```text
:
KeePassVeraCryptMount:2.0.2
:
```

The build stops if this file does not match `AssemblyInfo.cs`, if the update address is missing from
the update-check DLL or if it is present in the standard DLL. A fork needs its own address in
`KeePassVeraCryptMountExt.cs` and in the logic test.

### Line endings and GitHub's upload page

The repository stores C# files with a BOM and LF. Git creates CRLF at checkout (`.gitattributes`). The
[upload page](https://docs.github.com/en/repositories/working-with-files/managing-files/adding-a-file-to-a-repository)
of GitHub ignores `.gitattributes`: upload C# files with LF and BOM. It cannot delete files; delete a
file on its own page. Check a fresh clone afterwards.

## 6. Release checklist

1. Set the version in `Properties/AssemblyInfo.cs` (two lines), `version-info.txt`,
   `docs/CHANGELOG.md`, `docs/SECURITY.md` and `README.md` (also the name of the ZIP).
2. Run section 5 for both builds. Update the results in the
   [security notes](SECURITY-REVIEW.md#tests).
3. Run the Windows test below. Also try key files, Argon2, a failed mount and a volume that is already
   mounted.
4. Prepare the release as a draft with a new tag `v<version>` on `main` and the four files from
   `dist/`: `KeePassVeraCryptMount.dll`, `KeePassVeraCryptMount.plgx`,
   `KeePassVeraCryptMount-<version>-update-check.zip` and `SHA256SUMS.txt`. Commit no binaries.
5. Update `main` and publish the draft right after. KeePass reports the new version to users of the
   update-check build as soon as `version-info.txt` on `main` changes.
6. Check with a test profile of KeePass and the update-check build: **Help → Check for Updates** shows
   "Up to date" (GitHub can deliver the previous file for a few minutes). With the standard build, the
   status is "Unknown".

### Windows launch order test

Use a test database and two test volumes A and B with different passwords. In VeraCrypt, switch on
Secure Desktop and the background task, and note the PIM and the PRF / KDF that a manual mount of B
shows. Dismount all volumes and exit VeraCrypt before each case.

| Case | Steps | Expected result |
|---|---|---|
| KeePass first | Mount A from KeePass with Auto-Type. Then mount B from the tray icon. | A: regular desktop, the password is typed once. B: Secure Desktop. |
| VeraCrypt first | Start VeraCrypt and mount B. Mount A from KeePass. Dismount B and mount it again. | A: regular desktop. B: Secure Desktop both times, with the values noted before. The first tray icon remains. |
| Manual password | Uncheck Auto-Type for A and mount it from KeePass. Cancel, then mount B from VeraCrypt. | A: regular desktop, nothing is typed. B: Secure Desktop. |
| Secure Desktop off | Repeat the first two cases with the setting off. | All password windows open on the regular desktop. |
| Background task off | Mount A from KeePass. | VeraCrypt can exit while A stays mounted. |

Repeat the first case with a PIM, a PRF / KDF and Beep set for A: the password window of B can then show
these values.

## 7. When VeraCrypt changes

Check these places in the [source](https://github.com/veracrypt/VeraCrypt) of the new release:

| What | VeraCrypt | Plugin |
|---|---|---|
| Windows options `/q /v /k /letter /m /pim /hash /explore /beep /tc` | `src/Mount/Mount.c`, `ExtractCommandLine` | `VeraCryptArguments.BuildWindows` |
| `/q`: the saved settings are loaded after the mount | `Mount.c`, `OptionQuit` (`UsePreferences = FALSE`) and `WM_INITDIALOG` | every needed option is passed |
| Desktop of the password window | `Mount.c`, `bUseSecureDesktop`; `src/Common/Dlgcode.c`, `SecureDesktopDialogBoxParam` | no `/secureDesktop` |
| Linux options | `src/Main/CommandLineInterface.cpp` | `VeraCryptArguments.BuildUnix` |
| KDF names on the command line | Windows: `case OptionPkcs5`, `HashGetIdByName` (`src/Common/Crypto.c`); Linux: `FindKdfAlgorithm` | `KdfAlgorithms`, `MinimumWindowsVersion` |
| KDF names and order in the list | `get_kdf_name` (`src/Common/Pkcs5.c`), `src/Common/Crypto.h`; Linux: `src/Volume/Pkcs5Kdf.h` | `KdfAlgorithms.All`, test `KdfListMatchesVeraCrypt` |
| Password window on Windows | `IDD_PASSWORD_DLG` (`src/Mount/Mount.rc`), `IDC_PASSWORD` (1035), `IDC_PKCS5_PRF_ID` (5127), focus in `PasswordDlgProc` | `WindowsProbe`, `tests/e2e/fakevc.rc` |
| Prompt for a token PIN | `IDD_TOKEN_PASSWORD` (`src/Common/Common.rc`) | must not be recognized |
| Password window on Linux: volume path in the title | `MountOptionsDialog::UpdateTitle` (`src/Main/Forms/MountOptionsDialog.cpp`), text `ENTER_PASSWORD_FOR` in the language files | `XDoToolProbe.TitleNamesVolume`, test `LinuxWindowTitle`, `tests/e2e/e2e.sh` |
| Limits of label (32) and PIM (2147468) | `Mount.c` (`label=`), `MAX_PIM_VALUE` | `MaxLabelLength`, `MaxPim` |
| Removed functions | release notes | version checks in `VeraCryptArguments` |

If VeraCrypt removes one of the marks of its password window, the plugin types nothing and reports that
no password window appeared. No other window of VeraCrypt may have these marks.

## 8. When KeePass changes

| What | KeePass | Used by |
|---|---|---|
| Rules for PLGX files | `Plugins/PlgxPlugin.cs`, `Plugins/PlgxCsprojLoader.cs` | build, `.csproj` |
| `PerformIntoCurrentWindow`, `FilterSend`, `AutoTypeEventArgs` | `Util/AutoType.cs` | `PendingAutoType` |
| Checks before every key | `Util/SendInputExt/SiEngineStd.cs`, `ValidateState` | `TypingSafeguards` |
| Plugins are unloaded before the configuration is saved | `Forms/MainForm_Functions.cs`, `CleanUpEx` | `KeePassVeraCryptMountExt.Terminate` |
| Icon names | `Properties/Resources.resx` | `Resources` |
| Font of the dialogs on Linux | `UI/GlobalWindowManager.cs`, `CustomizeControl`; `UI/UISystemFonts.cs` | `Platform.FitToSystemFont` |
| Placeholders | `Util/Spr/SprEngine.cs` | `MountController.ExpandPlaceholders` |
| Update check | `Util/UpdateCheckEx.cs`, `Plugins/PluginInfo.cs` | `UpdateUrl`, `version-info.txt` |

Build and test with a new version: `KEEPASS_DIR=/path/to/KeePass bash tools/build.sh`, and
`KPSRC=/path/to/KeePass` for the GUI tests.
