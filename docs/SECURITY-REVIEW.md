# Security notes

What protects the password, which risks remain and how the plugin is tested. These notes cover
versions 1.0.7 to 2.0.2. They are based on the source code of KeePass 2.62 and of VeraCrypt 1.26.29
to 1.26.31, and on automated tests.

[Protections](#protections) · [Remaining risks](#remaining-risks) ·
[Secure Desktop and tray icon](#secure-desktop-and-tray-icon) ·
[Update-check build](#update-check-build) · [Findings](#findings) · [Tests](#tests)

## Protections

**Command line**

* The password is never passed to VeraCrypt on its command line.
* The values stored in an entry are checked and quoted. They cannot add VeraCrypt options.
* Paths accept only path placeholders and environment variables, no field references such as
  `{PASSWORD}`.

**Before typing**

* Typing starts only in the password window of the VeraCrypt process that the plugin started:
  * *Windows:* a dialog with VeraCrypt's password field and KDF list, found by their control IDs. The
    cursor must be in the password field.
  * *Linux:* a window with the volume path in its title. It must be the active window and have the
    keyboard focus.
* VeraCrypt's messages and its prompt for a token PIN do not meet these conditions. On Windows,
  neither does its PIM field.
* The window must pass two checks in a row, 150 ms apart, or three if the plugin had to bring it to
  the front. The last check follows right before the first key.
* Nothing is typed after the timeout, if VeraCrypt exits, if the database is closed or locked, or if
  VeraCrypt had to be started as administrator.

**While typing**

* Before every key, KeePass checks that the window is still active and has the same title. If not, it
  stops.
* The plugin types once per mount. It does not try again.
* The two KeePass options for these checks are switched on only while typing. The user's own values
  return afterwards, at the latest when KeePass exits or, after a crash, at its next start.

The control IDs are the same in every VeraCrypt from 1.19 to 1.26.31. VeraCrypt for Linux writes the
volume path into the title in all of these versions and in all 42 translations of 1.26.31. Release
1.26.31 shortens a path that is too long for the title bar, and the plugin accepts the shortened
forms. If a later VeraCrypt changes these marks, nothing is typed.

The title tells the password window from the other windows of the process, not one volume from
another: the plugin started this process for this one volume.

## Remaining risks

* **A focus change can expose part of a password.** The check and the key are two separate steps. If
  the focus changes between them, the key reaches the other window. Typing then stops. Measured with
  a test password of 35 characters:
  * *One key.* In 359 focus changes at random moments while KeePass was typing on Linux (120 with
    2.0.1, 239 with builds of 2.0.2), one character reached the other window in 50. Nothing was
    submitted.
  * *One paste.* With two-channel obfuscation, one of the keys is Ctrl+V, which pastes about half
    of the password. In 120 focus changes around that moment, 13 characters reached the other window
    in 3.
  * *Wine.* No character reached the other window in 24 runs with a focus change, without
    obfuscation.
* **KeePass watches the window, not the field.** Do not click into another field while KeePass is
  typing. A custom Auto-Type sequence can also change the field. On Linux, X11 does not report which
  field has the focus, so the plugin checks only the window.
* **Auto-Type sends keystrokes.** Malware under the same user account can record them or attack
  KeePass directly, and no plugin can prevent that. Two-channel obfuscation sends part of the
  password through the clipboard, so a record of the keys alone is incomplete. For the highest
  protection on Windows, mount in VeraCrypt itself with **Use Secure Desktop for password entry**.
* **Obfuscation can fail on Linux.** KeePass pastes one part of the password and types the rest between
  the pasted characters. If the window handles the paste too late, the order is wrong, and VeraCrypt
  reports a wrong password. This happened in 1 of 200 test runs. Mount again.
* **The PIM is visible.** VeraCrypt receives it on the command line, which other programs of the same
  user can read. To avoid this, leave **Use PIM** unchecked and type the PIM into VeraCrypt.
* **Secure Desktop is not used** for mounts started by the plugin, and VeraCrypt can keep options of
  such a mount ([next section](#secure-desktop-and-tray-icon)).
* **The PLGX cache is writable.** KeePass compiles a `.plgx` into a folder that the user account can
  change. The `.dll` in KeePass' own `Plugins` folder below `C:\Program Files` avoids this.

## Secure Desktop and tray icon

On Windows, the plugin starts VeraCrypt with `/q background`. VeraCrypt opens no main window, and if
its background task is enabled, it can stay in the tray. With VeraCrypt 1.26.31:

| Started first | Result |
|---|---|
| The mount from KeePass | The password window opens on the regular desktop, because VeraCrypt [loads its saved settings only after this mount](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L8527-L8552). Later mounts from the tray icon follow the saved Secure Desktop setting. |
| VeraCrypt, already in the tray | The mount from KeePass runs in a second VeraCrypt, which [cannot take over the tray icon](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L11768-L11786) and normally exits afterwards. Mounts from the tray icon follow the saved setting. |

* **Kept options.** A VeraCrypt that the plugin started and that stays in the tray uses the
  [PIM and PRF / KDF of that mount](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Mount/Mount.c#L5959-L5979)
  as defaults for later mounts. The Beep option can also stay on. To avoid this, start VeraCrypt
  first and leave it in the tray, or leave these options empty.
* **Desktop option.** The plugin passes no `/secureDesktop`. VeraCrypt
  [prefers this option to the saved setting](https://github.com/veracrypt/VeraCrypt/blob/7afc449f2bc69366e8b67b82ad66201325d318c3/src/Common/Dlgcode.c#L15078-L15094)
  until it exits. 2.0.0 passed `/secureDesktop n`, so later manual mounts could open on the regular
  desktop (finding U1).
* **Automatic dismount.** VeraCrypt's
  [background task](https://veracrypt.io/en/VeraCrypt%20Background%20Task.html) provides hotkeys,
  automatic dismount and notifications. A volume can stay mounted after VeraCrypt exits. Check the
  tray icon and the **Auto-Unmount** rules (**Settings → Preferences**, **Actions** tab).

On Linux and macOS, the plugin passes
[`--background-task`](https://veracrypt.io/en/Command%20Line%20Usage%20for%20Unix.html).

## Update-check build

The **standard build** gives KeePass no update address. KeePass lists the plugin with the status
"Unknown" and sends no request for it.

The **update-check build** differs only in this address and in its description under **Tools →
Plugins**. KeePass, not the plugin, reads [version-info.txt](../version-info.txt) from the `main`
branch of the repository and compares the version.

* **When.** At **Help → Check for Updates**, and at start, at most once a day, if **Tools → Options →
  Advanced → Check for update at KeePass startup** is on. Mounting a volume or opening a database
  causes no request.
* **Privacy.** GitHub receives the IP address, the time, the path (which names this plugin) and the
  HTTP headers ([GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement)).
  Others on the network can see the host name `raw.githubusercontent.com`. The request contains
  nothing about passwords, databases, volumes or the installed version. In tests, KeePass 2.62 sent
  the user agent "KeePass", and KeePass 2.36 a fixed anonymous login header.
* **Integrity.** The file comes over HTTPS and is not signed. A changed file could announce a false
  version or hide an update. KeePass downloads no plugin files. Updates are installed manually.
* **Availability.** If the file cannot be read, KeePass reports a failed check for the plugin.

## Findings

### In 1.0.7, fixed in 2.0.0

1.0.7 does not load in KeePass 2.62: its package contains the paths `..\..\License.txt` and
`..\..\LicenseInfo.txt`, and KeePass 2.62 refuses files outside the plugin folder. KeePass itself now
creates the package, and `tools/build.sh` checks its paths.

| # | Severity | Finding | Solution |
|---|---|---|---|
| S1 | High | The password was typed into whatever window was in front, in a test into KeePass itself. | Typing starts only in VeraCrypt's password window ([protections](#protections)). |
| S2 | Medium | The command line was joined from unchecked text. A crafted entry could add VeraCrypt options, and paths ending in `\` failed. | Values are checked and quoted. Tested with 3000 random argument lists. |
| S3 | Low | The PRF value was passed unchecked. A short value caused an error. | Fixed list of values. |
| S4 | Low | Saving replaced the entry's Auto-Type sequence and switched on two-channel obfuscation. | The entry's Auto-Type settings are read, never changed. |
| S5 | Low | The search for VeraCrypt ran a shell on Linux. On Windows, it started with a file association that the user account can change. | No shell. On Windows, the registration for all users and the standard folders come first. |
| S6 | Info | Paths accept no field references, so no secret reaches the command line. | Unchanged. |
| S7 | Info | The PIM is on VeraCrypt's command line. | Unchanged ([remaining risks](#remaining-risks)). |
| S8 | Info | KeePass asked the original project's server for updates. | Removed. The optional [update-check build](#update-check-build) uses this repository. |

| # | Reliability finding | Solution |
|---|---|---|
| R1 | **Mount** used the settings saved before, not those in the dialog. **Apply** and then **Cancel** lost the changes. | **Mount** saves and uses what the dialog shows. **Apply** saves at once. |
| R2 | `{DB_DIR}` and similar placeholders did not work. Relative paths depended on KeePass' current folder. | The placeholders work. Relative paths start at the KeePass program folder. Missing files are reported. |
| R3 | A drive letter in use was replaced by "Auto" when saving. | The entry keeps its letter. |
| R4 | VeraCrypt reads a PIM with a leading 0 as an octal number. The upper limit was too high. | The PIM is a decimal number from 1 to 2147468. |
| R5 | Linux: only one of several key files was used. | All key files are passed in one list. |
| R6 | VeraCrypt 1.26.7 or newer stopped with "command line error" for TrueCrypt mode and RIPEMD-160. | The plugin explains it before VeraCrypt starts. |
| R7 | A canceled administrator prompt or an invalid path ended in an unhandled error. | Messages that name the problem. |
| R8 | KeePass froze while waiting. A very large timeout could mean waiting forever. | A timer that does not block, 10 to 60 seconds. |
| R9 | Icons, dialogs and process objects were not released. | Fixed. |
| R10 | Volume IDs were case-sensitive and not checked. Quotes around a path were not removed. | IDs are checked, quotes removed, device paths passed on. |
| R11 | The build needed an external packer and a submodule, and each build had another version number. | A .NET SDK project with a fixed version and a reproducible DLL. |

Further risks considered in 2.0.0:

| # | Severity | Risk | Solution |
|---|---|---|---|
| T1 | Medium | VeraCrypt can ask for a token PIN before the password. A wrong PIN counts against the token's retry limit. | This prompt has no KDF list and is ignored. Scenario `tokenpin`. |
| T2 | Medium | The KeePass options for typing could stay on if KeePass exits at that moment. | Restored after typing, at exit and at the next start. |
| T3 | Low | Windows discards keys sent to a program that runs as administrator. | Nothing is typed. The status bar says so. |
| T4 | Info | The entry's database is not always the active one. | The database that contains the entry is used. |
| T5 | Low | Saving an entry on Linux erased its volume label. | The label is kept. |
| T6 | Low | KeePass' check of the title needs KeePass 2.36. | The PLGX requires 2.36. |
| T7 | Low | The wait of 3 seconds that 1.0.x saved is too short for a slow start. | At least 10 seconds. |
| T8 | Low | VeraCrypt for Windows accepts `/hash argon2id` only since 1.26.30. | The plugin checks the version first. |
| T9 | Info | Some images had a license that does not fit the GPL, or none. | The plugin contains no images. |
| T10 | Low | KeePass cannot type into the Secure Desktop. | 2.0.0 passed `/secureDesktop n`. Removed in 2.0.1 (U1). |
| T11 | Info | The plugin options had links to web pages. | Removed. |
| T12 | Low | An earlier build typed the password into the PIM field if the cursor was there. | The cursor must be in the password field. Scenario `pimfocus`. |

### In 2.0.0, fixed in 2.0.1

| # | Severity | Finding | Solution |
|---|---|---|---|
| U1 | High | Windows: after a mount by the plugin, later manual mounts could open on the regular desktop although Secure Desktop was switched on. VeraCrypt kept the option `/secureDesktop n`. | No desktop option is passed ([details](#secure-desktop-and-tray-icon)). |

### In 2.0.0 and 2.0.1, fixed in 2.0.2

| # | Severity | Finding | Solution |
|---|---|---|---|
| U2 | Low | Linux: the plugin accepted every window of the VeraCrypt process. If VeraCrypt showed a message instead of the password window, the password was typed into it, and the first space or Enter closed it. In 11 test runs, a window behind it received no input. | The title of the window must contain the volume path. Scenario `msgbox`. |
| U3 | Info | Linux: "no active window" was treated as a missing `xdotool`. It is reported on Wayland while a native Wayland program is in front, and with window managers that do not report the active window. Nothing was typed. | The plugin keeps checking. The message appears only if `xdotool` cannot be run. Scenarios `noactive` and `noxdotool`. |
| U4 | Info | Windows and Linux: if the title could not be read right before typing, KeePass typed without its check of the title. Seen only in a test on Linux that makes the query fail. | Typing starts only with a known title. Scenario `notitle`. |
| U5 | Info | Linux: KeePass shows dialogs in the font of the desktop. The plugin's dialogs did not grow with it. At 11 points, GNOME's default size, their buttons had no text. | The dialogs grow with the font. Windows is unchanged. |

## Tests

* **Logic tests:** 25 tests of the command lines, quoting, entries of 1.0.7, paths, PIM, KDFs, window
  titles on Linux and the update address.
* **[GUI tests](../tests/e2e/README.md):** 19 scenarios for each build with the real KeePass and a fake
  VeraCrypt, on Linux and, for the Windows code, in Wine.
* **[Manual test on Windows](MAINTAINING.md#windows-launch-order-test):** for Secure Desktop, tray
  icon and driver, which a fake VeraCrypt cannot show. These notes contain results of automated tests
  only.

### Results of 2.0.2

Automated runs with the release files on Linux and, for the Windows code, in Wine:

| Check | Result |
|---|---|
| 25 logic tests, both builds, KeePass 2.62 and 2.36 | pass |
| 19 GUI scenarios, both builds, KeePass 2.62, one run each | 37 of 38 runs pass. In one `stealrand` run on Linux, one character reached the other window ([remaining risks](#remaining-risks)). |
| PLGX of both builds in KeePass 2.36: `normal`, `msgbox`, `noactive`, `notitle` on Linux | pass |
| Two-channel obfuscation, both builds: `normal` on Linux and in Wine | pass, the password is exact |
| VeraCrypt 1.26.31 for Linux with an encrypted test volume | The volume is mounted. At a second mount, the message that it is already mounted stays open. Tested with short and shortened paths, with and without a UTF-8 locale, and with a non-ASCII path in a UTF-8 locale. Without one, VeraCrypt rejects such a path, and its message stays open. |
| The same in a Wayland session (Mutter 46.2, through XWayland), short and shortened path | same result |
| Wayland, fake VeraCrypt: a native Wayland window comes to the front around the start of typing, 14 runs | The password is not submitted. The message about `xdotool` does not appear. |
| Both dialogs on Linux with four desktop fonts (8 to 13 points), KeePass 2.62, and 2.36 with one font | All texts are visible. Changed values are saved and used. |
| Both dialogs in Wine | Identical to 2.0.1, compared by screenshots |
| Build with .NET SDK 10.0.116 from Microsoft and from Ubuntu | identical DLLs |

* With the published files of 2.0.1, `msgbox`, `noactive` and `notitle` fail on Linux, as intended.
* The Windows code differs from 2.0.1 only in the version number, in removed code without effect and in
  the condition that the window title is known before typing starts (U4).
* The runs with VeraCrypt used its option `nokernelcrypto`, because the test environment has no device
  mapper.
* Not covered: a Windows desktop with Secure Desktop, tray icon and driver, Wayland sessions other
  than Mutter, and macOS.

### Results of older versions

See these notes in [2.0.1](https://github.com/F2NA50OC1/KeePassVeraCryptMount/blob/v2.0.1/docs/SECURITY-REVIEW.md)
and [2.0.0](https://github.com/F2NA50OC1/KeePassVeraCryptMount/blob/v2.0.0/docs/SECURITY-REVIEW.md). The
scripts of 2.0.0 closed the other window without reading its input. Their results for `nowindow`,
`steal` and `stealrand` therefore do not show whether something was typed there.
