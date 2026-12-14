#!/bin/bash
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
# End-to-end test on Linux: real KeePass 2.62 (Mono) + plugin + a fake "veracrypt" program.
#   e2e.sh PLUGIN_FILE OUT_DIR SCENARIO
# Scenarios:
#   normal   - fake VeraCrypt shows a password window (zenity, same PID) -> password must arrive there
#   nowindow - fake VeraCrypt never shows a window while another program's window ("victim")
#              has the focus -> nothing may be typed anywhere
#   steal    - fake VeraCrypt shows its window, then another window is activated -> the plugin
#              must bring VeraCrypt back or not type; the victim must receive nothing
#   stealrand - the same, at a random moment 0-1.2 s after the password window appears
#   atoff    - Auto-Type disabled in the entry -> message first, VeraCrypt starts, nothing typed
set -eu
# shellcheck source=tests/e2e/common.sh
source "$REPO/tests/e2e/common.sh"
PLATFORM=linux
PLUGIN="$1"; OUT="$2"; SCENARIO="$3"
case "$SCENARIO" in
  normal|nowindow|steal|stealrand|atoff) ;;
  *) fail "unknown scenario" ;;
esac
KPSRC=${KPSRC:-$REPO/lib/KeePass}
TESTS=$REPO/build/bin/KeePassVeraCryptMount.Tests/Release/KeePassVeraCryptMount.Tests.exe
DISP=:${E2E_DISPLAY:-81}

prepare_case
mkdir "$OUT/vc"
cp -r "$KPSRC" "$OUT/kp"
cp "$PLUGIN" "$OUT/kp/Plugins/"
touch "$OUT/vc/test volume.hc"

# Replace the shell with Zenity so the test prompt has the launched process ID.
FAKE="$OUT/vc/veracrypt"
cat > "$FAKE" <<'EOF'
#!/bin/bash
set -eu
cd "$(dirname "$0")"
printf '%s\n' "$@" > argv.txt
echo $$ > pid.txt
if [[ "$FAKEVC_MODE" == nowindow ]]; then exec sleep 25; fi
exec zenity --password --title="Enter password for test volume.hc" > typed.txt
EOF
export FAKEVC_MODE=$SCENARIO
chmod +x "$FAKE"

# --- KeePass configuration: plugin options, no update check, short timeout --------------
cat > "$OUT/kp/KeePass.config.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<Configuration xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <Application><Start><CheckForUpdate>false</CheckForUpdate><CheckForUpdateConfigured>true</CheckForUpdateConfigured></Start></Application>
  <Custom>
    <Item><Key>veracrypt.exe.location</Key><Value>$FAKE</Value></Item>
    <Item><Key>veracrypt.autotype.wait.timeout</Key><Value>10000</Value></Item>
  </Custom>
</Configuration>
EOF

export HOME="$OUT/home"
AT=1; [ "$SCENARIO" = atoff ] && AT=0
mono "$TESTS" makedb "$OUT/vc/test.kdbx" "master" "$SECRET" "{DB_DIR}/test volume.hc" $AT >/dev/null

start_display

( cd "$OUT/kp" && exec mono KeePass.exe "$OUT/vc/test.kdbx" -pw:master ) >"$OUT/keepass.log" 2>&1 &
KPID=$!

# Wait for the main window, select the entry, open the context menu, click "Mount volume".
for _ in $(seq 1 60); do
  W=$(xdotool search --onlyvisible --name 'test.kdbx' 2>/dev/null | head -1)
  [ -n "$W" ] && break; sleep 0.5
done
[[ -n "$W" ]] || fail "KeePass did not open the test database"
sleep 3
xdotool windowactivate --sync "$W" 2>/dev/null; sleep 0.5
import -window root "$OUT/1_keepass.png" 2>/dev/null
# The entry list is to the right of the group tree; first row about 120 px below the window top.
# Absolute position of the first entry row (window placed the same way by openbox each time).
EX=${ENTRY_X:-450}; EY=${ENTRY_Y:-252}
xdotool mousemove "$EX" "$EY" click 1; sleep 0.7
xdotool mousemove "$EX" "$EY" click 3; sleep 1.2
import -window root "$OUT/2_menu.png" 2>/dev/null
# "Mount volume" is the first item of the context menu.
xdotool mousemove $((EX + 40)) $((EY + 12)) click 1
if [ "$SCENARIO" = atoff ]; then
  # The plugin must explain that Auto-Type is off for this entry, then start VeraCrypt.
  sleep 2.5; import -window root "$OUT/2b_atoff_message.png" 2>/dev/null; xdotool key Return
fi
capture_result
if [[ "$SCENARIO" == atoff ]]; then
  grep -Fq 'Enter password for test volume.hc' "$OUT/windows.txt" || fail "password dialog missing"
fi
check_result
