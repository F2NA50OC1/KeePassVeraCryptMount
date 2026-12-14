# KeePassVeraCryptMount

A [KeePass](https://keepass.info) plugin that mounts a [VeraCrypt](https://veracrypt.io) volume
(file container, partition or disk) from a KeePass entry. The password is either typed by
KeePass Auto-Type or entered manually.

This version continues KeePassVeraCryptMount 1.0.7 (2017), which no longer loads in KeePass
2.62. It keeps existing entry settings and adds Argon2 support.

The plugin comes in two builds with the same source code and version number: the
**standard build** gives KeePass no update address; the **update-check build** lets KeePass
look up the current version on GitHub ([details](docs/SECURITY-REVIEW.md#update-check-build)).

**Versions 2.0.0 - 2.0.1 were made entirely by AI**: the code changes, the security review, the
tests and this documentation. They build on the original code by the authors named under
[Credits and license](#credits-and-license).

* What changed: [docs/CHANGELOG.md](docs/CHANGELOG.md)
* Security and reliability notes: [docs/SECURITY-REVIEW.md](docs/SECURITY-REVIEW.md)
* Reporting a security problem: [docs/SECURITY.md](docs/SECURITY.md)
* Try it with a test database and a test volume before using it with a real vault.

## Requirements

* **KeePass 2.36 or newer** (tested with 2.62). Windows, or Linux/macOS with Mono.
* **VeraCrypt** (checked against VeraCrypt 1.26.31).
* Linux: `xdotool` (KeePass needs it for Auto-Type anyway).

## Install

The release page offers both builds. Its notes explain the choice and list the checksums.

* **Standard build:** `KeePassVeraCryptMount.dll` or `KeePassVeraCryptMount.plgx`.
* **Update-check build:** `KeePassVeraCryptMount-2.0.1-update-check.zip`, which contains the
  same two files.

1. Close KeePass. Remove any older copy of this plugin (either build, `.dll` or `.plgx`) from
   the KeePass `Plugins` folder.
2. Copy **one** file of the chosen build into `Plugins`, without renaming it:
   * `KeePassVeraCryptMount.dll` — recommended for KeePass 2.62 or newer;
   * `KeePassVeraCryptMount.plgx` — for any KeePass from 2.36 on (KeePass compiles it at start-up).
3. Start KeePass. Open **Tools → VeraCrypt Mount Plugin Options** and check that the path to
   `VeraCrypt.exe` is right (the search button finds a normal installation).

**Tools → Plugins** shows which build is loaded: the description of the update-check build
mentions GitHub. Switching builds works the same way; entry settings stay.

## Upgrading from 2.0.0

Save open work and dismount sensitive volumes. Fully exit VeraCrypt once, including
**Exit** on the tray icon near the clock. A copy started by 2.0.0 can keep the
`/secureDesktop n` override until it exits. [Replace the plugin](#install).
Check the [second prompt with two disposable volumes](docs/MAINTAINING.md#windows-launch-order-test)
before using real passwords.

## Use

* **Set up an entry:** select the entry whose password is the volume password and press
  **Ctrl+M**. Choose the volume, the drive letter and the options, then click **Mount** (or
  **Apply** to save only).
* **Mount:** right-click the entry → **Mount volume**. With "Hide dialog next time" checked the
  menu item has no "..." and mounts directly; Ctrl+M always opens the dialog.

The dialog:

| Setting | Meaning |
|---|---|
| Volume File \| Partition \| Harddrive | The volume: a file, a device path such as `\Device\Harddisk1\Partition2`, or a VeraCrypt volume ID `ID:` + 64 hex digits. KeePass placeholders like `{DB_DIR}` and `%ENVIRONMENT%` variables work. |
| KeyFile(s) | Key files or key file folders, separated by `;`. Security token key files (`token://...`) work too. |
| Drive letter | A letter, or `<Auto Select>` for the first free one (Linux: the VeraCrypt slot number). |
| Readonly, Removable, TimeStamp, Beep, Open Explorer | VeraCrypt's mount options `ro`, `rm`, `ts` (do not keep the container's modification time), `/beep`, `/explore`. Removable and Beep do not exist on Linux. |
| Windows explorer volume label | Optional name of the drive in Explorer (at most 32 characters, Windows only). |
| Auto-Type | Types the entry's password into VeraCrypt. Uncheck to type it manually; this does not enable [Secure Desktop](docs/SECURITY.md#password-entry). |
| PRF / KDF | The volume's key derivation function, as VeraCrypt's own list calls it. **Autodetection** always works; choosing the right one only makes mounting faster. **Argon2** needs VeraCrypt 1.26.30 or newer on Windows. |
| Use PIM | The volume's PIM, if it has one. Note: the PIM is passed to VeraCrypt on its command line, which other programs running under the same user account can read; to avoid this, leave it unchecked and type the PIM into VeraCrypt. The password is never passed on the command line. |
| TrueCrypt Mode | Only for TrueCrypt volumes with VeraCrypt 1.25.9 or older. |
| Hide dialog next time | One-click mounting: the menu item becomes "Mount volume" (no "...") and mounts with the saved settings without opening this dialog. Ctrl+M still opens it. |

## Auto-Type and focus changes

The plugin checks the active window against the VeraCrypt process it started. Windows also
checks that the password field has focus. On Linux, the plugin can check the X11 window
but cannot distinguish the password field from other controls.

KeePass tries the entry's Auto-Type sequence once, using `{PASSWORD}{ENTER}` if the sequence
is empty. The entry's two-channel obfuscation setting still applies. A custom sequence
can move focus inside a dialog.

**Keep the password window in front until typing ends.** KeePass checks the active window
before sending each key. If focus changes between a check and the keystroke, part of the
password can reach another window. If interrupted, check where the input went and cancel
the prompt before retrying. Uncheck Auto-Type to avoid sending simulated keystrokes.

## Messages and what they mean

| Message | Meaning |
|---|---|
| Status bar "Auto-Type attempted. Check VeraCrypt for the result." | Check whether the volume mounted. An attempt alone cannot confirm that the whole password arrived. |
| Status bar "Auto-Type cancelled. Check VeraCrypt before retrying." | Some input may already have been sent. Check the active window and cancel the prompt before retrying. |
| "The VeraCrypt program was not found. Set its location in Tools > VeraCrypt Mount Plugin Options." | The path in the plugin options is empty or wrong; the search button there finds a normal installation. |
| Status bar "VeraCrypt did not show its password window in time, nothing was typed." | No password window appeared (VeraCrypt showed an error, or the volume was mounted with a cached password). Increase the wait in the plugin options on a slow computer. |
| Status bar "VeraCrypt finished without asking for a password, nothing was typed." | VeraCrypt ended on its own, e.g. it mounted with a cached password or reported an error. |
| "The plugin did not type the password, because it could not confirm that VeraCrypt's password window was the active window..." | Another window was in front. Type the password into VeraCrypt manually. |
| "Auto-Type is disabled for this entry (or its group) in KeePass..." | The entry's Auto-Type tab has Auto-Type switched off; VeraCrypt still opens, type the password there. |
| KeePass reports "the target window is disallowed by the application policy" | The plugin temporarily asks KeePass to stop if the window title changes. This can trigger the warning even without an administrator policy. Check the active window before retrying. |
| Status bar "VeraCrypt runs as administrator, so KeePass cannot type into it." | VeraCrypt.exe is set to "Run as administrator"; Windows blocks typing into it. Type the password manually. |
| "Argon2 needs VeraCrypt 1.26.30 or later for Windows" | Update VeraCrypt, or choose Autodetection. |
| "TrueCrypt mode is not supported by VeraCrypt 1.26.7 and later" / "HMAC-RIPEMD-160 is not supported..." | Old entry settings: uncheck TrueCrypt Mode, or choose another PRF/KDF (Autodetection always works). |

## Upgrading from 1.0.7

Nothing to convert: entries keep their mount settings (same field names), and the plugin options
keep their values. Noticeable differences:

* **Mount** in the dialog now saves the settings and mounts what the dialog shows (1.0.7 mounted
  the previously saved settings). **Apply** saves without mounting. KeePass keeps the previous
  values in the entry's History, and asks to save the database as usual.
* The plugin no longer changes the entry's Auto-Type settings. Entries set up with 1.0.7 already
  have the sequence `{PASSWORD}{ENTER}`; that is what is typed.
* Relative volume paths are relative to the KeePass program folder. For a container next to the
  database, use `{DB_DIR}\container.hc`.
* The maximum wait for VeraCrypt's password window is at least 10 seconds (it was 3 seconds).
  Typing starts as soon as the window is ready, so a longer maximum costs nothing.
* TrueCrypt mode and HMAC-RIPEMD-160 were removed from VeraCrypt in 1.26.7. With a newer
  VeraCrypt, the plugin reports this before VeraCrypt starts.
* Neutral look: no icon of its own (1.0.7 showed VeraCrypt logos) and no "Donate" / "Help"
  links in the options dialog. If VeraCrypt is not found, "Mount volume" says where to set its
  path (1.0.7 greyed the item out).

## Build from source

On Linux, install the .NET 8 SDK, Mono and Python 3. Extract the KeePass 2.62 portable
ZIP into `lib/KeePass` and run the following command from the repository root.

```bash
bash tools/build.sh
```

One command produces both builds. The four release files are in `dist/`. The contents
of the update-check ZIP are also in `dist/update-check/`.

For a single DLL, see [Windows build commands](docs/MAINTAINING.md#windows-dll-builds).
The [maintainer guide](docs/MAINTAINING.md#5-build-and-test) also covers both test
configurations and release packaging.

## Credits and license

* [KeePassTrueCryptMount](https://bitbucket.org/schalpat/keepasstruecryptmount): Patrick Schaller (2010-2013)
* [KeePassVeraCryptMount 1.0.x](https://bitbucket.org/fbourqui/keepassveracryptmount/src/master/): Frédéric Bourqui (2015-2017)
* Versions 2.0.0 - 2.0.1: KeePassVeraCryptMount contributors (2026), made entirely by AI

GNU General Public License, version 3 or any later version: [LICENSE](LICENSE)
(up to 1.0.7: version 2 or any later version, which allows this). Copyright notices and history
of included material: [LicenseInfo.txt](LicenseInfo.txt).
This plugin is not affiliated with KeePass or VeraCrypt (IDRIX).
