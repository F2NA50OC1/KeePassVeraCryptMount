# KeePassVeraCryptMount

A [KeePass](https://keepass.info) plugin that mounts [VeraCrypt](https://veracrypt.io) volumes
(container files, partitions, disks) from a KeePass entry. KeePass Auto-Type enters the password,
or it is typed manually.

It continues KeePassVeraCryptMount 1.0.7 (2017), which does not load in KeePass 2.62. Existing
entries keep their settings.

**Versions 2.0.0 to 2.0.2 were made entirely by AI**: the code, the security review, the tests and
the documentation. The automated tests run on Linux and, for the Windows code, in Wine. Try the
plugin with a test database and a test volume before using it with real ones.

## Requirements

* **KeePass** 2.36 or newer (tested with 2.36 and 2.62) on Windows, or on Linux with Mono. macOS
  is not covered by the tests.
* **VeraCrypt** (checked against 1.26.31).
* **Linux:** `xdotool`, and `xsel` for two-channel obfuscation. Auto-Type needs X11, or XWayland
  in a Wayland session (tested only with Mutter 46.2, GNOME's window manager).

## Install

1. Close KeePass and delete any older copy of this plugin from its `Plugins` folder.
2. Copy **one** file from the
   [latest release](https://github.com/F2NA50OC1/KeePassVeraCryptMount/releases/latest) into
   `Plugins`. Keep its name.
3. Start KeePass, open **Tools → VeraCrypt Mount Plugin Options** and check the path to VeraCrypt.
   The search button finds a normal installation.

| File | For |
|---|---|
| `KeePassVeraCryptMount.dll` | KeePass 2.62 or newer |
| `KeePassVeraCryptMount.plgx` | KeePass 2.36 or newer (compiled by KeePass when it starts) |
| `KeePassVeraCryptMount-2.0.2-update-check.zip` | The same two files in a build that lets KeePass look up new versions on GitHub ([details](docs/SECURITY-REVIEW.md#update-check-build)). Extract it and copy one of them. |

## Upgrade

Replace the plugin file as described above. Entries and plugin options stay as they are.

* **From 2.0.0 on Windows:** dismount all volumes and exit VeraCrypt once, including **Exit** on its
  tray icon. A copy started by 2.0.0 ignores the saved Secure Desktop setting until it exits.
* **From 1.0.x:** relative volume paths now start at the KeePass program folder. For a container
  next to the database, use `{DB_DIR}\container.hc`. TrueCrypt mode and HMAC-RIPEMD-160 need
  VeraCrypt 1.25.9 or older. The [changelog](docs/CHANGELOG.md#200) lists all differences.

## Use

* **Set up an entry:** select the entry that holds the volume password and press **Ctrl+M**.
  Choose the volume, the drive letter and the options. **Mount** saves and mounts, **Apply** only
  saves.
* **Mount:** right-click the entry → **Mount volume**.

| Setting | Meaning |
|---|---|
| Volume File \| Partition \| Harddrive | A file, a device such as `\Device\Harddisk1\Partition2`, or a volume ID (`ID:` and 64 hex digits). KeePass placeholders like `{DB_DIR}` and `%ENVIRONMENT%` variables work. |
| KeyFile(s) | Key files or folders, separated by `;`. Security token key files (`token://...`) work too. |
| Drive letter | A letter, or `<Auto Select>` for the first free one. On Linux: the VeraCrypt slot number. |
| Readonly, Removable, TimeStamp, Beep, Open Explorer | VeraCrypt's options `ro`, `rm`, `ts` (do not keep the container's modification time), `/beep` and `/explore`. Removable and Beep do not exist on Linux. |
| Windows explorer volume label | Name of the drive in Explorer, at most 32 characters (Windows only). |
| Auto-Type | KeePass types the password. Uncheck it to type the password manually. |
| PRF / KDF | Autodetection works for every volume; the right choice only mounts faster. The names are those of VeraCrypt for Windows. Argon2 needs VeraCrypt 1.26.30 or newer on Windows. |
| Use PIM | The volume's PIM. VeraCrypt receives it on the command line, which other programs of the same user can read. To avoid this, leave it unchecked and type the PIM into VeraCrypt. |
| TrueCrypt Mode | Only for TrueCrypt volumes with VeraCrypt 1.25.9 or older. |
| Hide dialog next time | **Mount volume** mounts with the saved settings, without this dialog. Ctrl+M still opens it. |

## Password entry

* **Keep VeraCrypt's password window in front until typing ends.** If the focus changes while
  KeePass is typing, part of the password can reach another window, with two-channel obfuscation
  about half of it at once ([details](docs/SECURITY-REVIEW.md#remaining-risks)).
* The plugin types once, and starts only in the password window of the VeraCrypt process it
  started. If it cannot confirm that window, it types nothing.
* The entry's Auto-Type sequence is used, or `{PASSWORD}{ENTER}` if it has none. To make the
  keystrokes harder to record, switch on **Two-channel auto-type obfuscation** on the entry's
  **Auto-Type** tab.
* The password is never passed on the command line.
* VeraCrypt's Secure Desktop is not used for these mounts. To use it, start the mount in VeraCrypt.

## Messages

Most messages say what to do. These need some context:

| Message | Meaning |
|---|---|
| "Auto-Type attempted. Check VeraCrypt for the result." | KeePass has sent the keys. Only VeraCrypt shows whether the volume is mounted. |
| "Auto-Type cancelled. Check VeraCrypt before retrying." | Part of the password may have been typed. Cancel VeraCrypt's password window, then mount again. |
| "VeraCrypt did not show its password window in time, nothing was typed." | VeraCrypt showed a message instead, for example that the volume is already mounted, or it started slowly. The plugin options set the maximum wait. |
| "VeraCrypt finished without asking for a password, nothing was typed." | VeraCrypt mounted the volume with a cached password, or it stopped with an error. |
| "... the target window is disallowed by the application policy ..." | Another window came to the front, so KeePass stopped typing. The plugin switches this KeePass check on while typing; it does not need an administrator policy. |

## Build and verify

The release files are built with **.NET SDK 10.0.116** and **KeePass 2.62**. The same versions give
identical DLLs, so a download can be checked against the source. On Linux, with Mono, Python 3 and
.NET SDK 10.0.116:

1. Get the source of the release:
   `git clone --branch v2.0.2 https://github.com/F2NA50OC1/KeePassVeraCryptMount`
2. In the new folder, extract the KeePass 2.62 portable ZIP into `lib/KeePass` and run
   `bash tools/build.sh`.
3. Compare the downloaded file with your own build in `dist` (update-check build: the files from the
   ZIP with those in `dist/update-check`):

```bash
sha256sum ~/Downloads/KeePassVeraCryptMount.dll dist/KeePassVeraCryptMount.dll
diff <(python3 tools/plgx.py list ~/Downloads/KeePassVeraCryptMount.plgx | sort) \
     <(python3 tools/plgx.py list dist/KeePassVeraCryptMount.plgx | sort)
```

The two DLL checksums must be the same. For the PLGX, only the line `FileUuid` may differ: every
build gets a new package ID, so the checksums of the PLGX and of the ZIP always differ. The
[maintainer guide](docs/MAINTAINING.md#5-build-and-test) covers Windows builds, tests and packaging.

## Documentation

* [Changelog](docs/CHANGELOG.md)
* [Security notes](docs/SECURITY-REVIEW.md): protections, remaining risks, findings, test results
* [Security policy](docs/SECURITY.md): supported versions, reporting a security problem
* [Maintainer guide](docs/MAINTAINING.md): design, rules, build, tests, release

## Credits and license

* [KeePassTrueCryptMount](https://bitbucket.org/schalpat/keepasstruecryptmount): Patrick Schaller (2010-2013)
* [KeePassVeraCryptMount 1.0.x](https://bitbucket.org/fbourqui/keepassveracryptmount/src/master/): Frédéric Bourqui (2015-2017)
* Versions 2.0.0 to 2.0.2: KeePassVeraCryptMount contributors (2026), made entirely by AI

GNU General Public License, version 3 or any later version: [LICENSE](LICENSE). Copyright notices and
license history: [LicenseInfo.txt](LicenseInfo.txt). This plugin is not affiliated with KeePass or
VeraCrypt (AM Crypto).
