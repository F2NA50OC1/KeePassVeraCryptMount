# Testing the mount command and Auto-Type

Use only the synthetic test database. These tests use a fake VeraCrypt and record test input,
arguments, window titles and screenshots. Never substitute a real database, password or volume.

## Check the runner without a desktop

From the repository root, run `bash tests/e2e/test_runner.sh`. This checks the result parser
and runs the real suite wrapper against short, controlled shell scripts. It requires Bash
and standard Linux tools, including `cmp` and GNU `timeout`.

A child must exit with status 0 and print exactly one result line reading `RESULT: PASS`.
Missing or conflicting results, unknown scenarios, setup errors, timeouts and failures
all make the suite exit nonzero. It continues through the remaining tests and shows the
log path for each unsuccessful case.

## Run the GUI suite

1. Follow [the build instructions](../../docs/MAINTAINING.md#5-build-and-test) to create
   `dist/` and the test executable. Use KeePass 2.62 portable in `lib/KeePass` or set `KPSRC`.
2. Install Mono, Xvfb, openbox, xdotool, xprop (x11-utils), zenity, Python 3, GNU coreutils and
   ImageMagick (`import`).
3. For the Windows tests, install Wine, wine-mono and MinGW-w64. Use a **disposable Wine
   prefix** with wine-mono installed. The default is `$HOME/.wine-kpvcm`. Each run stops
   the Wine server in that prefix and replaces its `drive_c/kp` and `drive_c/vc` directories.
4. From the repository root, build the fake executable and run the suite.

```bash
mkdir -p build/fakevc
x86_64-w64-mingw32-windres tests/e2e/fakevc.rc -O coff -o build/fakevc/r.o
x86_64-w64-mingw32-gcc -municode -mwindows -o build/fakevc/VeraCrypt.exe \
    tests/e2e/fakevc.c build/fakevc/r.o -lshell32
bash tests/e2e/run_all_e2e.sh
```

The runner creates a fresh directory inside `RUNS` (default `/tmp/kpvcm-runs`).
It runs 7 Linux/Mono and 8 Windows/Wine cases, including the DLL and PLGX, with the
standard build in `dist/`. For the update-check build, run
`DIST=$PWD/dist/update-check bash tests/e2e/run_all_e2e.sh`; the test configuration turns
off KeePass' automatic update check, so these cases contact no server.
The scripts allow 14 seconds after launching the mount, beyond the configured 10-second
Auto-Type timeout, and each scenario has a 240-second overall timeout. Adjust `ENTRY_X` and
`ENTRY_Y` on Linux or `ENTRY_DX` and `ENTRY_DY` in Wine if the KeePass layout differs.

To run one case, supply a new output directory. For example, run
`bash tests/e2e/e2e.sh dist/KeePassVeraCryptMount.dll /tmp/kpvcm-example normal`.
Use `wine_e2e.sh` for Wine. The separate `kp_try_plugin.sh` only collects startup diagnostics.

## What a pass means

Every scenario checks the complete argument list from the test entry. Windows must start
with `/q background` and omit `/secureDesktop`. Linux must start with `--background-task`.
The volume path, read-only flag, PIM and hash must match. Windows also checks that the
expected test dialog or no-window mode was reached.

| Scenario | Requirement |
|---|---|
| `normal` | The submitted password matches the synthetic value, including quotes, spaces and `&`. |
| `nowindow` | The fake starts without a window. The other window receives no text. |
| `msgbox` (Wine) | Only an error message box is requested. No password is submitted. |
| `tokenpin` (Wine) | The PIN field stays untouched, including before pressing OK. |
| `pimfocus` (Wine) | Focus starts on the PIM. No password or PIM text is entered. |
| `steal`, `stealrand` | Another window takes focus immediately or after a random delay. It must receive no text. Any submitted password must be complete. |
| `atoff` (Linux) | Auto-Type is disabled for the KeePass entry. The prompt appears without a submitted password. |

### Checking the other window

For each of the seven cases that use a second window, a separate control dialog must
first record `x` followed by a space and a newline. The actual test then opens a fresh
dialog. Only a single newline is a successful empty submission. Missing files,
zero bytes, an extra space, or any other text fail the test.

Window activation and Return use separate `xdotool` invocations. A chained key command
can target the search result using an event that Zenity ignores. See the
[xdotool event delivery notes](https://github.com/jordansissel/xdotool/blob/main/xdotool.pod#sendevent-notes).
If the window stays open for four seconds after Enter, the case fails.
A focus switch counts once the other window appears in a record of every change of the
active window (`xprop -spy`). KeePass or the plugin can take the focus back within
milliseconds, for example with KeePass' warning after an aborted Auto-Type, so a later
check of the active window is not used. Without that record entry the case fails.

Treat a single stray character as a failure. Preserve the first result and the delay
in `delay.txt` for a randomized focus change. Report results from reruns separately.

On Windows the fake dialog records a marker on unexpected edits even if the dialog is
never submitted. Zenity reports text on submission only. These tests cannot prove that
a field was always empty or that focus changed at every possible instant.

A test double cannot verify tray ownership, automatic dismount or Windows desktop isolation.
Complete the [native Windows checks](../../docs/MAINTAINING.md#windows-launch-order-test)
with disposable volumes before publishing.
