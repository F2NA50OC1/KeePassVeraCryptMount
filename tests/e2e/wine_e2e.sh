#!/bin/bash
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
# End-to-end test of the WINDOWS code path: KeePass 2.62 for Windows running in Wine (wine-mono),
# the plugin, and a fake VeraCrypt.exe that shows a real Win32 password dialog (#32770 + ES_PASSWORD).
#   wine_e2e.sh PLUGIN_FILE OUT_DIR SCENARIO
#   (normal | nowindow | msgbox | tokenpin | pimfocus | steal | stealrand; see fakevc.c)
set -eu
# shellcheck source=tests/e2e/common.sh
source "$REPO/tests/e2e/common.sh"
PLATFORM=wine
PLUGIN="$1"; OUT="$2"; SCENARIO="$3"
case "$SCENARIO" in
  normal|nowindow|msgbox|tokenpin|pimfocus|steal|stealrand) ;;
  *) fail "unknown scenario" ;;
esac
KPSRC=${KPSRC:-$REPO/lib/KeePass}
TESTS=$REPO/build/bin/KeePassVeraCryptMount.Tests/Release/KeePassVeraCryptMount.Tests.exe
export WINEPREFIX=${WINEPREFIX:-$HOME/.wine-kpvcm} WINEDEBUG=-all HOME=$HOME
DISP=:${WE2E_DISPLAY:-96}
C="$WINEPREFIX/drive_c"

prepare_case
[[ -f "$REPO/build/fakevc/VeraCrypt.exe" && -d "$C" ]] || fail "missing fake VeraCrypt or test Wine prefix"
rm -rf "$C/kp" "$C/vc"
cp -r "$KPSRC" "$C/kp"; cp "$PLUGIN" "$C/kp/Plugins/"
mkdir -p "$C/vc"; cp "$REPO/build/fakevc/VeraCrypt.exe" "$C/vc/"; touch "$C/vc/test volume.hc"
cat > "$C/kp/KeePass.config.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<Configuration xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <Application>
    <LastUsedFile><Path>C:\vc\test.kdbx</Path></LastUsedFile>
    <Start><CheckForUpdate>false</CheckForUpdate><CheckForUpdateConfigured>true</CheckForUpdateConfigured><OpenLastFile>true</OpenLastFile></Start>
  </Application>
  <Custom>
    <Item><Key>veracrypt.exe.location</Key><Value>C:\vc\VeraCrypt.exe</Value></Item>
    <Item><Key>veracrypt.autotype.wait.timeout</Key><Value>10000</Value></Item>
  </Custom>
</Configuration>
EOF
mono "$TESTS" makedb "$C/vc/test.kdbx" "master" "$SECRET" '{DB_DIR}\test volume.hc' >/dev/null

start_display
export FAKEVC_MODE=$SCENARIO
[ "$SCENARIO" = stealrand ] && export FAKEVC_MODE=steal
wineserver -k 2>/dev/null || true
sleep 0.5

# (Some wine-mono versions abort with two command line arguments, so the database is opened as
#  "last used file" and the master password is typed into KeePass' own dialog.)
# Minimal environment: wine-mono can fail on environment variables that contain line breaks.
env -i HOME="$HOME" DISPLAY="$DISPLAY" WINEPREFIX="$WINEPREFIX" WINEDEBUG="$WINEDEBUG" PATH=/usr/bin:/bin \
    LANG=C.UTF-8 FAKEVC_MODE="$FAKEVC_MODE" wine 'C:\kp\KeePass.exe' >"$OUT/keepass.log" 2>&1 &
for _ in $(seq 1 120); do
  D=$(xdotool search --onlyvisible --name 'Open Database' 2>/dev/null | head -1); [ -n "$D" ] && break; sleep 0.5
done
[[ -n "$D" ]] || fail "database prompt missing"
sleep 2; xdotool windowactivate --sync "$D" 2>/dev/null; sleep 0.5; xdotool type --delay 60 master; sleep 0.3; xdotool key Return
for _ in $(seq 1 120); do
  W=$(xdotool search --onlyvisible --name 'test.kdbx' 2>/dev/null | head -1); [ -n "$W" ] && break; sleep 0.5
done
[[ -n "$W" ]] || fail "KeePass did not open the test database"
sleep 4
xdotool windowactivate --sync "$W" 2>/dev/null; sleep 0.6
import -window root "$OUT/1_keepass.png" 2>/dev/null
# First entry row, relative to the KeePass window (Wine places it differently than Mono).
# (Wine sometimes replaces the window right after start: look it up again if needed.)
GEOM=""
for _ in 1 2 3 4 5; do
  GEOM=$(xdotool getwindowgeometry --shell "$W" 2>/dev/null) && [ -n "$GEOM" ] && break
  sleep 1; W=$(xdotool search --onlyvisible --name 'test.kdbx' 2>/dev/null | head -1)
done
[[ -n "$GEOM" ]] || fail "missing KeePass window coordinates"
eval "$GEOM"
EX=$((X + ${ENTRY_DX:-210})); EY=$((Y + ${ENTRY_DY:-115}))
xdotool mousemove "$EX" "$EY" click 1; sleep 0.8
xdotool mousemove "$EX" "$EY" click 3; sleep 1.5
import -window root "$OUT/2_menu.png" 2>/dev/null
xdotool mousemove $((EX + 40)) $((EY + 12)) click 1
capture_result
for file in argv.txt ready.txt typed.txt pim.txt unexpected.txt pid.txt; do
  if [[ -f "$C/vc/$file" ]]; then cp "$C/vc/$file" "$OUT/"; fi
done
check_result
