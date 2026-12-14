# Security and reliability notes

For the 2.0.1 fix, see [why the launch order mattered](#why-the-launch-order-mattered).
Read the [remaining risks](#remaining-risks) before using Auto-Type. This review covers
1.0.7 through 2.0.1 and draws on the source of KeePass 2.62 and of VeraCrypt (release tags
1.26.29, 1.26.30 and 1.26.31: `src/Mount/Mount.c`,
`src/Mount/Mount.rc`, `src/Common/Common.rc`, `src/Common/Crypto.c`, `src/Common/Dlgcode.c`,
`src/Common/Pkcs5.c`, `src/Main/CommandLineInterface.cpp`).

## Why 1.0.7 no longer loads

KeePass 2.62 added "path validation for files extracted from a PLGX file". The 1.0.7 PLGX was
built with a third-party packer that stored two files as `..\..\License.txt` and
`..\..\LicenseInfo.txt`. Older KeePass versions therefore wrote these two files two folders above
their temporary build folder (into `%LOCALAPPDATA%`); KeePass 2.62 refuses the whole plugin with
"Attempted to perform an unauthorized operation". The plugin code itself compiles unchanged.
2.0.0 is packed by KeePass itself from a clean folder, and the build script fails if any stored
path points outside the plugin folder.

## Findings in 1.0.7

### Security

| # | Severity | Finding in 1.0.7 | Fix in 2.0.0 |
|---|----------|------------------|--------------|
| S1 | High | **Password typed into whatever window is in front.** After starting VeraCrypt the plugin called `WaitForInputIdle` (returns immediately on Mono and does not mean that the password window is shown or focused on Windows) and then auto-typed `{PASSWORD}{ENTER}` into the current foreground window. If VeraCrypt was slow, showed an error first, or the user switched windows, the password and an Enter went into another program (chat, browser, terminal) or into KeePass itself. Reproduced: in KeePass 2.62 the password was typed into KeePass' own window and the Enter opened the entry editor. | The plugin waits (without blocking KeePass) for the password window of *the VeraCrypt process it started*. Windows: a dialog box of that process with an input field and VeraCrypt's KDF list, which is the foreground window with the keyboard focus in an input field. Linux: the active X11 window, which must also have the keyboard focus, must belong to that process (xdotool). The state must hold on two checks in a row (three after the plugin brought the window to the front), is checked again right before typing (KeePass `FilterSend` event), and while typing KeePass checks before *every key* that the active window is unchanged and still has the title of VeraCrypt's window (otherwise it stops). Nothing is typed on timeout, if VeraCrypt exits, or if the database is closed or locked meanwhile. Test results: see "How this was tested". 2.0.1: a key sent at the moment of a focus change can still reach the other window (see [Remaining risks](#remaining-risks)). |
| S2 | Medium | **Command line built by string concatenation.** Values were quoted only when they contained a space; quotes and backslashes were never escaped. A crafted entry (e.g. in a shared or imported database) could add VeraCrypt options (key files, mount options, ...). No shell is involved, so no arbitrary commands. Normal paths ending in `\` also broke. | Arguments are built as a list and quoted per platform (Windows: the `CommandLineToArgvW` rules VeraCrypt uses; Linux: Mono's argument splitting). Every value is validated (drive letter A-Z, PIM digits in VeraCrypt's range, KDF from a fixed list, label length and characters, no control characters, no quotes in Windows paths). Verified with round-trip tests, including 3000 random strings. |
| S3 | Low | PRF value cut with `Substring(5)` and passed unchecked; values shorter than 5 characters crashed. | Fixed list of accepted values, matched against what VeraCrypt accepts on Windows and Linux. |
| S4 | Low | Saving the dialog silently overwrote the entry's Auto-Type sequence and switched on two-channel Auto-Type obfuscation (uses the clipboard). | Entry Auto-Type settings are never changed. The plugin types the entry's own sequence if it has one, else `{PASSWORD}{ENTER}`. |
| S5 | Low | VeraCrypt search: Linux ran `/bin/sh -c 'which veracrypt'`; Windows read the user-overridable file association first. | PATH searched in code; Windows uses the machine-wide registration and the standard install folder first. |
| S6 | Info | Only path placeholders are expanded in paths; field references such as `{PASSWORD}` are not, so no secret reaches the command line. The password itself was never on the command line. | Unchanged (environment variables added). |
| S7 | Info, unchanged | The **PIM** is passed on VeraCrypt's command line (`/pim`), which other programs of the same user can read. VeraCrypt has no other non-interactive way. | Documented in the dialog's tool tip and the README: leave "Use PIM" unchecked and type the PIM into VeraCrypt if this matters. |
| S8 | Info | At each update check, KeePass contacted the original project's server (`UpdateUrl`). | Removed in 2.0.0. The standard 2.0.1 build supplies no address. The optional [update-check build](#update-check-build) uses this repository's version file. |

### Reliability

| # | Finding in 1.0.7 | Fix in 2.0.0 |
|---|------------------|--------------|
| R1 | "Mount" mounted the previously *saved* settings, not what the dialog showed; "Apply" then "Cancel" lost the applied changes. | "Mount" saves and mounts exactly what the dialog shows; "Apply" saves immediately (with a KeePass history entry). |
| R2 | `{DB_DIR}`, `{DB_PATH}` etc. never worked (no database passed to KeePass' placeholder engine); relative paths depended on KeePass' current folder, which changes when file dialogs are used. | Database passed; relative paths are relative to the KeePass program folder (`{APPDIR}`); missing volume or key files are reported before VeraCrypt starts. |
| R3 | If the entry's drive letter was in use (e.g. volume already mounted), saving the dialog silently changed it to "Auto". | The entry's letter is always listed. |
| R4 | PIM passed as typed: VeraCrypt reads command line numbers with a leading 0 as octal (`0123` = 83). Upper limit 9,999,999 instead of VeraCrypt's 2,147,468. | PIM normalised to a plain decimal number in VeraCrypt's range. |
| R5 | Linux: several key files were passed as repeated `-k` options; VeraCrypt for Linux takes one comma list, so only one key file was used. | `--keyfiles=a,b` with commas in names escaped as `,,`. |
| R6 | VeraCrypt 1.26.7 removed TrueCrypt mode and RIPEMD-160: VeraCrypt aborted with "command line error". | Clear message before VeraCrypt starts (version read from VeraCrypt.exe). |
| R7 | Unhandled exceptions shown as KeePass error dialogs: VeraCrypt failing to start (e.g. UAC cancelled), invalid paths, short PRF values, out-of-range timeout in the options dialog. | All handled with plain messages; VeraCrypt set to "run as administrator" is started via UAC. |
| R8 | KeePass froze while waiting (`WaitForInputIdle` + `Thread.Sleep(1000)` on the UI thread); a large timeout value in the config could become negative = wait forever. | Non-blocking timer; maximum wait clamped to 10-60 s. |
| R9 | Icon handle leaked each time a dialog opened; dialogs and process objects not disposed; one event handler not removed on exit. | Fixed. |
| R10 | `ID:` volumes case-sensitive and unvalidated; paths stored with quotes; device paths. | `ID:` + 64 hex digits validated; quotes removed; `\Device\...` and `\\?\Volume{...}` passed through. |
| R11 | Build depended on a NuGet build tool, a `git://` submodule of KeePass and produced a different version number on every build. | SDK project, fixed version, deterministic build, no submodule, no .resx; no images of its own. |

## Further safeguards in 2.0.0

| # | Severity | Risk | Safeguard |
|---|----------|------|-----------|
| T1 | Medium | **Security token PIN window taken for the password window (Windows).** With token key files and VeraCrypt's password cache, VeraCrypt can show its "Security token password/PIN required" dialog before the password window. Typing the volume password there would also count as a wrong PIN against the token's retry limit (tokens lock after a few). | The password window must contain VeraCrypt's password field *and* its KDF list (identified by their control IDs, see T12), which the PIN dialog (`IDD_TOKEN_PASSWORD`) and message boxes do not have. End-to-end scenario `tokenpin`. |
| T2 | Medium | **KeePass settings staying changed.** While typing, the plugin switches on two KeePass options (cancel on window change, and a window title filter). If KeePass saved its configuration in that second (KeePass closed, Windows shut down), they would stay on and restrict the user's own Auto-Type. | `TypingSafeguards`: restored right after typing, in the plugin's `Terminate` (KeePass unloads plugins before it saves its configuration), and through a marker in the configuration that is checked at the next start. Only filters created by the plugin are removed. |
| T3 | Low | **VeraCrypt run as administrator:** Windows (UIPI) silently drops keystrokes from a normal program into an elevated one; typing would silently go nowhere. | When Windows had to elevate VeraCrypt, the plugin does not type and says so in the status bar. |
| T4 | Info | **Database of the entry assumed to be the active one** (as in 1.0.7). KeePass' own entry functions look up the database that contains the entry instead. | Same lookup as KeePass (`SafeFindContainerOf`): changes are saved in, and `{DB_DIR}` refers to, the entry's own database. |
| T5 | Low | **Volume label erased on Linux:** 1.0.7 erased the label of an entry when its settings were saved on Linux; a database used on Windows and Linux lost it. | The hidden label is kept unchanged on Linux and only checked on Windows. |
| T6 | Low | **Minimum KeePass version:** the window title filter (`AutoTypeAbortOnWindows`) exists since KeePass 2.36; older versions cannot compile the plugin. | PLGX prerequisite 2.36 (older KeePass versions report "A newer KeePass version is required to open this file."); compiled against 2.35 (fails, as expected), 2.36-2.39, 2.40, 2.47, 2.53.1, 2.57.1, 2.61.1, 2.62. |
| T7 | Low | **Too short wait:** 1.0.x saved 3000 ms in almost every configuration (the options dialog stored its default on OK). Since typing now waits for the real window, a slow first start of VeraCrypt (after boot, virus scanner) would end with "nothing was typed". | Minimum and default 10 s; typing still starts as soon as the window is ready. |
| T8 | Low | **Argon2 on older VeraCrypt:** VeraCrypt for Windows accepts `/hash argon2id` only since 1.26.30 (1.26.29 introduced Argon2 but only knew an internal name); an older VeraCrypt would stop with "command line error". | The plugin reads VeraCrypt's version and explains it before starting VeraCrypt. Autodetection (the default) works with every version. |
| T9 | Info | **Images and licenses:** two button icons of 1.0.x were "free for non-commercial use" / CC BY-NC-ND, which conflicts with distributing the plugin under the GPL; the VeraCrypt logos and the picture of the menu came without license information. | The plugin ships no images and has no icon of its own; its small buttons use KeePass' own icons at run time (text if KeePass ever renames them). |
| T10 | Low | **Secure Desktop.** KeePass cannot type into VeraCrypt's Secure Desktop. VeraCrypt started with `/q` does not load its preferences (`Mount.c`, `OptionQuit`: `UsePreferences = FALSE`), so its password window is on the normal desktop even when "Use Secure Desktop for password entry" is on; relying on this side effect would break Auto-Type if VeraCrypt changed it. | For entries with Auto-Type checked, the plugin actively passes `/secureDesktop n` (VeraCrypt 1.20 and newer; the command line value overrides the preference, `Dlgcode.c`, `SecureDesktopDialogBoxParam`), so Auto-Type works as intended. Entries with Auto-Type unchecked get no such option. 2.0.1: removed again; VeraCrypt keeps this option for the life of the process, which can stay in the tray (U1). |
| T11 | Info | **Links to web pages:** the options dialog had a "Donate" link and a "Help" link to the original author's pages. | Removed: the plugin opens no web pages. |
| T12 | Low | **Other fields and windows of VeraCrypt (Windows).** The check accepted the keyboard focus in any input field of a VeraCrypt dialog that had an input field and a list box. With the cursor in the PIM field, the password went into the PIM field (shown by a control test with the earlier build); VeraCrypt's main window (volume path field, whose history VeraCrypt can save) or its Mount Options dialog would also have qualified. | VeraCrypt's password field (`IDC_PASSWORD`, 1035) and KDF list (`IDC_PKCS5_PRF_ID`, 5127) are identified by their control IDs, the same in every VeraCrypt from 1.19 to 1.26.31, and the cursor must be in the password field itself; otherwise the plugin waits and types nothing. End-to-end scenario `pimfocus`. |

Reviewed and found correct (no change needed): command line quoting against VeraCrypt's parser
(`CommandLineToArgvW`), the label limit (1-32 characters, `Mount.c`), the PIM limit
(`MAX_PIM_VALUE` 2147468), the meaning of `/m ts` (do not preserve the container's timestamp),
KDF names and order (`get_pkcs5_prf_name`), KeePass' per-key checks in `SiEngineStd.ValidateState`
(identical in KeePass 2.36 and 2.62), KeePass' exit order (`CleanUpEx` unloads plugins before
saving the configuration), handling of locked or closed databases while waiting.

## Found in 2.0.0, fixed in 2.0.1

| # | Severity | Finding in 2.0.0 | Fix in 2.0.1 |
|---|----------|------------------|--------------|
| U1 | High | A manual mount could use the regular desktop despite a saved Secure Desktop preference when 2.0.0 launched VeraCrypt first. The old tests checked the initial arguments only. | Retain `/q background` and omit `/secureDesktop`. See `WindowsLaunch` and the [two-volume test](MAINTAINING.md#windows-launch-order-test). |

### Why the launch order mattered

The [1.0.7 plugin](https://bitbucket.org/fbourqui/keepassveracryptmount/src/90d5c840420d00ead887887f4c9cdff9be16e90b/src/KeepassVeraCryptMount/PwEntryExtension.cs#lines-55)
used `/q background`: VeraCrypt mounts without opening its main window and, if its
background task is enabled, can stay in the system tray. Version 2.0.0 added
`/secureDesktop n` on supported Windows versions when Auto-Type was selected
(tag `v2.0.0`, `VeraCryptArguments.BuildWindows`).
That override applied to every password and PIN prompt in the same process.

1. **First prompt.** VeraCrypt 1.26.31 [parses `/q background`](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L10790-L10817)
   and [skips the first preference load](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L8195-L8246).
   Secure Desktop defaults to off for this prompt.
2. **KeePass first.** If VeraCrypt stays in the tray, it [then loads the saved settings](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L8527-L8552).
   In 2.0.0 the [explicit command-line choice took precedence](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Common/Dlgcode.c#L15078-L15094).
   Later manual prompts could open on the regular desktop despite a checked preference.
3. **VeraCrypt first.** When the user's own VeraCrypt already has the tray icon, the
   [second process cannot claim it](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L11768-L11786).
   It normally exits after the plugin mount. The first process keeps its settings.

**Fix.** Keep `/q background`. Omit all explicit desktop switches. The Auto-Type decision
stays in `MountController` and has no effect on the launch arguments. The plugin
leaves other processes and saved preferences alone. A copy launched by 2.0.0 can keep its
override until it exits. [Upgrade steps](../README.md#upgrading-from-200).

Result with 2.0.1:

| Started first | What happens next with VeraCrypt 1.26.31 |
|---|---|
| KeePass mounts a volume first | The first prompt normally uses the regular desktop. If VeraCrypt stays in the tray, it loads the saved settings. A manual mount from its tray icon then follows the saved Secure Desktop setting. |
| VeraCrypt is already running in the tray | KeePass starts a separate copy for the plugin mount. It normally exits afterward. Manual mounts in the original copy keep using the saved settings. |

### What remains in the tray

The [background task](https://veracrypt.io/en/VeraCrypt%20Background%20Task.html) provides hotkeys,
automatic dismount and notifications. A mounted drive alone provides no evidence that these
features are running. Check the tray icon and the **Auto-Unmount** rules (VeraCrypt 1.26.31:
**Settings → Preferences**, **Actions** tab). A drive can remain mounted after VeraCrypt exits.

On Windows, [an explicit PIM and PRF/KDF can still become defaults](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L5959-L5979)
for unrelated volumes in that process. Beep can persist too. This also applied to 1.0.7.
To keep such values separate, start VeraCrypt normally first and leave the tray icon running,
or omit the optional values. Enter a sensitive PIM directly in VeraCrypt.

Linux and macOS keep the existing [`--background-task` option](https://veracrypt.io/en/Command%20Line%20Usage%20for%20Unix.html).

## Remaining risks

* **A focus change can expose part of a password.** KeePass 2.62 checks the window in
  `SiEngineStd.ValidateState` before sending a key. Delivery is a separate operation.
  On Linux, `SiEngineUnix` calls `xdotool`. A focus switch in between can direct input
  to another window. Two series of 18 Linux test runs switched the focus 0.05 to 1.1 s after
  the password window appeared: one with the standard release build, one with an earlier
  2.0.1 build; both have the same Auto-Type code as the update-check build. One character of
  the test password reached the other window in 1 and in 4 of the runs. Characters typed
  before the switch stayed in VeraCrypt's field; typing then stopped and nothing was
  submitted. Under Wine, no character reached the other window in the 8 runs with a focus
  change (4 with each build). These observations establish neither a maximum amount of text
  nor a general probability, and the same check cannot guarantee delivery on Windows.
* Keep the intended field focused. A custom sequence can change fields inside the same
  window. The plugin checks the Windows password field before typing. KeePass monitors
  the top-level window while sending. A cancellation can follow partial input.
* Auto-Type sends keystrokes. Malware running under the same Windows account can record them, or
  attack KeePass directly; no plugin can prevent that. For the highest security, mount with
  VeraCrypt itself with "Use Secure Desktop for password entry" on.
* VeraCrypt's Secure Desktop is not used for the password window of mounts started by the
  plugin, with or without Auto-Type: VeraCrypt started with `/q` loads its preferences only
  after the mount (U1).
* A running tray instance can retain mount options. Check the next prompt, including
  its PIM and PRF/KDF, before continuing.
* On Linux, X11 cannot tell whether the focus is in a password field, nor tell VeraCrypt's
  password window from its other dialogs; the check is "the active, focused window belongs to the
  started VeraCrypt process".
* The PIM is on VeraCrypt's command line (S7).
* KeePass compiles `.plgx` plugins into a cache folder that the user account can write to
  (see KeePass' plugin security notes). The `.dll` in KeePass' own `Plugins` folder (in
  `C:\Program Files`, which needs admin rights to change) avoids that.

## Update-check build

The **standard build** supplies no update address to KeePass. KeePass lists the plugin with
the status "Unknown" and sends no request for it; its PLGX contains the shared source with
the update code inactive. New versions appear on the repository's Releases page.

The **update-check build** overrides `UpdateUrl` and mentions GitHub in its description under
**Tools → Plugins**; the decompiled code of the two DLLs differs in nothing else. KeePass, not
the plugin, downloads [version-info.txt](../version-info.txt) from the repository's `main`
branch and compares the version with the installed file version (`UpdateCheckEx` and
`PluginInfo` in KeePass 2.62).

* **When.** **Help → Check for Updates** checks at any time, also with automatic checks
  turned off. Automatic checks follow **Tools → Options → Advanced → Check for update at
  KeePass startup** and run at most once a day. Mounting, Auto-Type and opening a database
  do not trigger a check.
* **Privacy.** GitHub receives the public IP address, the time, the path (which identifies
  this plugin) and the HTTP headers of each request; see the
  [GitHub privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
  Network observers can see the host `raw.githubusercontent.com` (a proxy that decrypts
  HTTPS also sees the path). The request contains no password, key file, database, entry or
  volume details, installed version or installation identifier. In the local server tests
  below, KeePass 2.62 sent the user agent "KeePass" and no other data; KeePass 2.36 sent no
  user agent and a fixed anonymous login header. Header details can vary by environment.
* **Integrity.** The file comes over HTTPS without a signature (KeePass can verify signed
  version files; this project does not sign it). A changed or cached file can announce a
  false version or hide or delay an update. KeePass downloads no plugin files: updates are
  installed manually, after checking the release.
* **Availability.** If the file cannot be read, KeePass reports the check as failed for
  the plugin. A version raised on `main` is announced at once, so the
  [release checklist](MAINTAINING.md#6-release-checklist) publishes the release right after
  the source.

## How the plugin is tested

* The 24 logic tests cover complete Windows and Unix argument lists with Auto-Type on
  and off, quoting and validation, entry compatibility, paths, KDFs, labels, timeouts and
  the update address and description. A separate argument selects the expected build.
  Swapping DLLs must fail the test.
* `bash tests/e2e/test_runner.sh` checks the reporting rules without a desktop. A test
  must exit successfully and print exactly one successful result. A single stray space
  and a zero-byte output file are separate failure cases. A focus switch counts only if
  the other window was recorded as active.
* The [GUI suite](../tests/e2e/README.md) runs KeePass with a fake VeraCrypt in 15
  scenarios on Linux and Wine, for each build. The fake records the Windows dialog and
  unexpected edits in protected fields. A second-window test must first prove that its
  receiver records a test character followed by a space. Any unexpected input fails the test.
* [Native Windows tests](MAINTAINING.md#windows-launch-order-test) use two disposable
  volumes. A fake dialog cannot verify Secure Desktop, driver behavior or tray ownership.

### End-to-end results of 2.0.1

All 15 scenarios of `tests/e2e/run_all_e2e.sh` pass with both release builds (DLL and PLGX;
Linux/Mono and the Windows code path in Wine), one run each per build. In the 7 scenarios
with a second window, the control dialog first recorded `x` and a space, the record of the
active window confirmed the switch, and the second window then reported an empty field.
VeraCrypt received `/q background` and the entry's options on Windows, and
`--background-task` and the entry's options on Linux; no `/secureDesktop`.
Both PLGX files compile and load in KeePass 2.36. With .NET SDK 8.0.134 and KeePass 2.62
both DLL builds are reproducible; the standard DLL is byte-identical to the 2.0.1 build
before the update-check build was added. A pass covers only the focus-change timings that
were tested: in two series of 18 Linux runs with fixed switch times, one character reached
the other window in 1 and in 4 of the runs (see [Remaining risks](#remaining-risks)).

### Update check results of 2.0.1

KeePass' own **Help → Check for Updates** ran on Linux/Mono against a local server that
answered for `raw.githubusercontent.com` with a locally trusted certificate, using the exact
address in the release files:

| Release file | KeePass | version-info.txt | KeePass result |
|---|---|---|---|
| update-check DLL | 2.62 | 2.0.1 | Up to date |
| update-check DLL | 2.62 | 2.0.2 | New version available; also from the automatic check at start |
| update-check DLL | 2.62 | missing | Update check failed |
| update-check PLGX | 2.62 and 2.36 | 2.0.1 | Up to date |
| update-check PLGX | 2.62 | 2.0.2 | New version available |
| standard DLL and PLGX | 2.62 | 2.0.1 | Unknown; no request for the plugin |

**Tools → Plugins** showed the description of each build. The live address on GitHub can only
be checked after publishing (see the [release checklist](MAINTAINING.md#6-release-checklist)).

The 24 logic tests pass for both builds against KeePass 2.62 and 2.36; run with the other
build's DLL, the update test fails. Two changes to a copy of the source checked the
packaging: an extra space in the `#if` directive of `KeePassVeraCryptMountExt.cs`, and a
third file with its own `#if UPDATE_CHECK` block. In both cases, the sources of the
update-check PLGX, compiled as KeePass does on Mono (`mcs`), produced the update address
and the same code paths as the update-check DLL; the standard PLGX produced neither.

### End-to-end results of 2.0.0

All scenarios passed with the release build. The scripts did not read the other window, so
for the three scenarios that use one the result is marked "not established" (see the
correction below).

| Scenario | Linux (Mono) | Windows code path (Wine) |
|---|---|---|
| normal: exact password arrives (spaces, quotes, `&`) | DLL and PLGX: pass | DLL and PLGX: pass; the fake VeraCrypt.exe (version 1.26.31 like the real one) receives `/secureDesktop n` |
| nowindow: other program in front, no VeraCrypt window | DLL and PLGX: not established | not established |
| msgbox: VeraCrypt shows only an error box | - | pass, nothing typed |
| tokenpin: VeraCrypt shows only a token PIN dialog | - | pass, nothing typed (T1) |
| pimfocus: cursor in VeraCrypt's PIM field | - | pass, nothing typed (T12) |
| steal: other program activated right after the window appears | not established | not established (VeraCrypt brought back, password typed there) |
| stealrand: other program activated at a random moment (0-1.2 s after the window appears) | 10 runs: not established (in one run VeraCrypt was brought back and the password typed there) | 10 runs: not established (in two runs VeraCrypt was brought back and the password typed there) |
| atoff: Auto-Type disabled in the entry | pass (message first, nothing typed) | - |

Also: the PLGX compiles and loads in KeePass 2.36, 2.47, 2.57.1 and 2.62 (Mono) and in KeePass
2.62 for Windows (Wine); the menu items and both dialogs show no plugin icon and no links; Esc
closes the mount dialog; after a mount and a normal exit, KeePass' configuration contains only the plugin's
two options (`veracrypt.exe.location`, `veracrypt.autotype.wait.timeout`).

### Correction to earlier results

The 2.0.0 scripts sent Enter to the other window in a way that window ignores, then closed it
without reading its contents. Their passes for `nowindow`, `steal` and `stealrand` therefore
cannot establish that the other window received no input. In Linux test runs with
corrected scripts, single characters of the test password reached the other window
(see [Remaining risks](#remaining-risks)). 2.0.1 corrects the scripts and leaves the
Auto-Type engine unchanged.

Run the suite on the exact build being evaluated. Keep failed runs and their synthetic
test data. A later clean run cannot invalidate an earlier observation.
