# GUI tests

These tests run the real KeePass with the plugin and a fake VeraCrypt. The fake records its arguments
and the submitted password. Never use a real database, password or volume.

## Check the test scripts

`bash tests/e2e/test_runner.sh` checks the evaluation of the results. It needs only Bash and standard
Linux tools, no desktop.

A case passes only if it ends with status 0 and prints exactly one line `RESULT: PASS`. A missing or
contradictory result, an unknown scenario, a setup error or a timeout is a failure. The suite continues
after a failure, prints the path of the log and ends with a nonzero status.

## Run the suite

1. [Build](../../docs/MAINTAINING.md#5-build-and-test) `dist/` and the logic test program, which
   creates the test database. KeePass 2.62 is expected in `lib/KeePass`, or in the folder `KPSRC`.
2. Install Mono, Xvfb, openbox, xdotool, xsel, xprop (x11-utils), zenity, Python 3, GNU coreutils and
   ImageMagick (`import`).
3. For the Windows code, install Wine with wine-mono and MinGW-w64. Use a **disposable Wine prefix**
   (default `$HOME/.wine-kpvcm`): each case stops its Wine server and replaces its folders `drive_c/kp`
   and `drive_c/vc`.
4. From the repository root, build the fake VeraCrypt and start the suite:

```bash
mkdir -p build/fakevc
x86_64-w64-mingw32-windres tests/e2e/fakevc.rc -O coff -o build/fakevc/r.o
x86_64-w64-mingw32-gcc -municode -mwindows -o build/fakevc/VeraCrypt.exe \
    tests/e2e/fakevc.c build/fakevc/r.o -lshell32
bash tests/e2e/run_all_e2e.sh
DIST=$PWD/dist/update-check bash tests/e2e/run_all_e2e.sh
```

The suite has 11 cases on Linux and 8 in Wine, most with the DLL and three with the PLGX. The second
command tests the update-check build. KeePass' automatic update check is off, so no case contacts a
server. Each case gets a new folder below `RUNS` (default `/tmp/kpvcm-runs`).

If the KeePass window has another layout, adjust the click position with `ENTRY_X` and `ENTRY_Y`
(Linux) or `ENTRY_DX` and `ENTRY_DY` (Wine).

One case, with a new output folder (for Wine: `wine_e2e.sh`):

```bash
bash tests/e2e/e2e.sh dist/KeePassVeraCryptMount.dll /tmp/kpvcm-example normal
```

## Scenarios

Every scenario checks the complete argument list. The Windows list starts with `/q background` and has
no `/secureDesktop`, the Linux list starts with `--background-task`. On Linux, the fake uses the titles
of VeraCrypt: its password window names the volume path, its message box does not.

| Scenario | Requirement |
|---|---|
| `normal` | The submitted password is exact, including quotes, spaces and `&`. |
| `nowindow` | VeraCrypt shows no window. The other window receives nothing. |
| `msgbox` | VeraCrypt shows only a message box. It stays open; a space or Enter would close it. |
| `noactive` (Linux) | No active window is reported until one second after the password window appears. Nothing is typed before that, then the password is exact. |
| `notitle` (Linux) | The title cannot be read right before typing. The plugin says that it could not confirm the window. Nothing is typed. |
| `noxdotool` (Linux) | `xdotool` is not installed. The plugin says so. Nothing is typed. |
| `tokenpin` (Wine) | VeraCrypt asks only for a token PIN. The field stays untouched. |
| `pimfocus` (Wine) | The cursor is in the PIM field. Nothing is typed. |
| `steal`, `stealrand` | Another window takes the focus at once or after a random delay. It receives nothing. A submitted password must be complete. |
| `atoff` (Linux) | Auto-Type is off for the entry. The password window appears and stays empty. |

How the scripts check this:

* **Other window.** Before the test, a control window must record `x`, a space and Enter. The other
  window must then submit exactly one empty line.
* **Focus switch.** A switch counts only if a record of all changes of the active window (`xprop -spy`)
  contains the other window. KeePass or the plugin can take the focus back within milliseconds.
* **Empty password window.** On Linux, the test presses Enter at the end, and an empty line must arrive.
  In Wine, the fake records every change in a field that must stay untouched.
* **Message text.** The text is copied with Ctrl+C from the message box.

A fake VeraCrypt cannot show the tray icon, automatic dismount or
the Secure Desktop. For these, see the [Windows test](../../docs/MAINTAINING.md#windows-launch-order-test).

## Known failures

Keep the result of a failed run, repeat the case and report both results.

### KeePass did not open the test database

On Linux, a PLGX case can end with this message before the plugin is used. KeePass compiles a PLGX at
its first start and sometimes ignores the database on its command line while doing so. In 60 starts
each with KeePass 2.62 and Mono 6.8, this happened 6 times with a PLGX whose plugin does nothing, and
never with the DLL.

### A stray character in `stealrand`

On Linux, `stealrand` can fail with one character in the other window. KeePass checks the active window
before each key, but the focus can change between the check and the key. This happened in 50 of 359
switches while KeePass was typing ([remaining risks](../../docs/SECURITY-REVIEW.md#remaining-risks)).
More than one character, or a failure in `steal` or `nowindow`, has another cause: the test entry does
not use two-channel obfuscation.
