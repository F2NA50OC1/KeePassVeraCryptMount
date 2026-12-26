# Changelog

## 2.0.2

To update, replace the plugin file.

### Fixed

* **Linux:** if VeraCrypt showed a message instead of its password window, for example that the
  volume is already mounted, the plugin typed into it and closed it before it could be read. Typing
  now starts only in a window whose title contains the volume path. VeraCrypt gives only its
  password window such a title.
* **Linux:** if no active window was reported, for example because a native Wayland program was in
  front, the plugin stopped with the message that `xdotool` is required. It now keeps checking
  until the timeout. The message appears only if `xdotool` cannot be run.
* **Linux:** with a desktop font of 11 points, GNOME's default size, the buttons of both dialogs had
  no text and some labels were cut off. The dialogs now grow with the font, as KeePass' own do.
* **Windows and Linux:** if the window title could not be read right before typing, typing started
  without KeePass' check of the title. The plugin now keeps checking instead.
* The links in the security policy also work on GitHub's **Security and quality** page.

### Changed

* The release files are built with .NET SDK 10.0.116 instead of 8.0.134, because support for
  .NET 8 ended on 10 November 2026. `global.json` fixes the version, so a rebuild gives the same
  DLL checksums. The requirements of the plugin are unchanged.
* The documentation is shorter. The README shows how to compare a downloaded DLL or PLGX with one
  built from the source. The [remaining risks](SECURITY-REVIEW.md#remaining-risks) describe what a
  focus change means with two-channel obfuscation.
* Code without effect, an unused test script and version notes in the source files were removed.

### Tests

* New on Linux: VeraCrypt's message box, no active window, an unreadable window title, missing
  `xdotool`, and window titles recorded from VeraCrypt 1.26.31.
* The message box test for the Windows code now requires that the box stays open. Before, it did
  not notice input into the box.

## 2.0.1

After updating from 2.0.0 on Windows, exit VeraCrypt once ([upgrade](../README.md#upgrade)).

### Fixed

* **Windows:** later manual mounts follow VeraCrypt's saved Secure Desktop setting again. 2.0.0
  passed `/secureDesktop n` when it started VeraCrypt. That VeraCrypt could stay in the tray and
  kept using the regular desktop until it exited.

### Added

* An optional [update-check build](SECURITY-REVIEW.md#update-check-build). When KeePass checks for
  updates, it reads [version-info.txt](../version-info.txt) from GitHub and reports a newer version.
  The standard build gives KeePass no update address, as in 2.0.0. **Tools → Plugins** shows which
  build is loaded.

### Changed

* The status bar reports an attempt or a cancellation, not a result. The tool tip of **Auto-Type**
  explains that unchecking it does not switch on Secure Desktop.
* The search in the plugin options has its own message if it finds nothing. Unexpected errors in the
  plugin options are shown as a message.
* The documentation describes that a focus change while typing can still send a key to another
  window.

### Tests and packaging

* The GUI tests read the input of the other window and confirm each focus switch. The scripts of
  2.0.0 did neither.
* `tools/build.sh` creates both builds. It stops if `version-info.txt` does not match the version or
  if one of the DLLs has the wrong update address.
* The PLGX is created without a display if KeePass 2.62 is used.

## 2.0.0

First version after 1.0.7 (2017). The [security notes](SECURITY-REVIEW.md#findings) describe the
problems behind these changes.

### Compatibility

* Loads in KeePass 2.62. Works with KeePass 2.36 or newer.
* Entries and plugin options of 1.0.x keep their values. The menu items and Ctrl+M are the same.
* Relative paths start at the KeePass program folder, not at KeePass' current folder.
* License: GNU General Public License, version 3 or any later version (1.0.x: version 2 or any later
  version).

### New

* The PRF / KDF list has the names and the order of VeraCrypt 1.26, with BLAKE2s and Argon2. Argon2
  needs VeraCrypt 1.26.30 or newer on Windows.
* `{DB_DIR}` and the other path placeholders work. `~/` works on Linux.
* **Mount** saves and mounts what the dialog shows. **Apply** saves at once. Esc closes the dialog.
* **Mount volume** stays enabled if VeraCrypt is not found and then says where to set the path.

### Security

* Auto-Type starts only in the password window of the VeraCrypt process the plugin started. KeePass
  checks before every key that this window is still in front. Nothing is typed after the timeout, or
  if the database is closed or locked.
* On Windows, the password is not typed into the prompt for a token PIN, the PIM field or
  VeraCrypt's error messages.
* If VeraCrypt runs as administrator, Windows blocks typing into it. The plugin says so.
* The values of an entry are checked and quoted. They cannot add VeraCrypt options.
* The entry's Auto-Type settings are no longer overwritten.
* The plugin contacts no server and opens no web page. 1.0.x asked the original project's server for
  updates and had links to web pages.
* With Auto-Type checked, `/secureDesktop n` is passed to VeraCrypt (removed in 2.0.1).

### Reliability

* KeePass stays usable while the plugin waits for VeraCrypt. The maximum wait is 10 to 60 seconds,
  10 by default (1.0.x: 3). Typing starts as soon as the window is ready.
* Missing volume and key files are reported before VeraCrypt starts. With VeraCrypt 1.26.7 or newer,
  a message explains that TrueCrypt mode and HMAC-RIPEMD-160 are no longer supported.
* An entry keeps its drive letter while the letter is in use. A PIM with a leading 0 is read as a
  decimal number.
* The database that contains the entry is used if several databases are open.
* Linux: several key files work, and saving an entry keeps its volume label. In a Wayland session,
  VeraCrypt is started under XWayland, so that Auto-Type can reach it.

### Other

* The plugin contains no images. Its buttons use KeePass' own icons.
* The project builds with the .NET SDK. The DLL is reproducible, and KeePass itself creates the PLGX.

## 1.0.7 and older

Original project by Frédéric Bourqui (2015-2017).
