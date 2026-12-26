#!/bin/bash
# Regression checks for reporting only. No GUI, KeePass or VeraCrypt required.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=tests/e2e/common.sh
source "$HERE/common.sh"
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
mkdir "$OUT/vc"

expect() {
    local expected_status=$1 label=$2 status=0 output
    shift 2
    output=$("$@") || status=$?
    if [[ "$status" != "$expected_status" ]]; then
        printf 'FAIL %s (expected exit %s, got %s)\n%s\n' "$label" "$expected_status" "$status" "$output"
        exit 1
    fi
    echo "PASS $label"
}

PLATFORM=linux
SCENARIO=normal
expect 1 "no launch" check_result
printf '%s\n' --background-task --mount-options=ro --pim=485 --hash=sha512 "$OUT/vc/test volume.hc" > "$OUT/vc/argv.txt"
expect 1 "missing password" check_result
printf '%s\n' "$SECRET" > "$OUT/vc/typed.txt"
expect 0 "complete Linux mount" check_result
SCENARIO=noactive
expect 1 "active window not queried" check_result
echo getactivewindow > "$OUT/unanswered.txt"
expect 0 "password typed after waiting" check_result
SCENARIO=notitle
echo "it could not confirm that VeraCrypt's password window was active" > "$OUT/message.txt"
expect 1 "password typed without the window title" check_result
echo > "$OUT/vc/typed.txt"
expect 0 "nothing typed without the window title" check_result
rm "$OUT/unanswered.txt"
expect 1 "window title not queried" check_result
SCENARIO=noxdotool
expect 1 "another message instead of the one about xdotool" check_result
echo "it could not run 'xdotool'" > "$OUT/message.txt"
expect 0 "message about xdotool shown" check_result
echo x > "$OUT/vc/typed.txt"
expect 1 "input without xdotool" check_result
SCENARIO=atoff
expect 1 "input with Auto-Type disabled" check_result
echo > "$OUT/vc/typed.txt"
expect 0 "no input with Auto-Type disabled" check_result
SCENARIO=msgbox
echo KeePass > "$OUT/windows.txt"
expect 1 "message box closed" check_result
echo VeraCrypt >> "$OUT/windows.txt"
expect 0 "message box still open" check_result
SCENARIO=normal
echo '--background-task' > "$OUT/vc/argv.txt"
expect 1 "truncated command" check_result

PLATFORM=wine
printf '%s\n' /q background /m ro /pim 485 /hash sha512 /v 'C:\vc\test volume.hc' > "$OUT/argv.txt"
echo password > "$OUT/ready.txt"
printf '%s' "$SECRET" > "$OUT/typed.txt"
expect 0 "complete Windows mount" check_result
echo tokenpin > "$OUT/ready.txt"
expect 1 "wrong test dialog" check_result
echo password > "$OUT/ready.txt"
SCENARIO=steal
expect 1 "missing other window" check_result
: > "$OUT/victim.txt"
expect 1 "no submission from other window" check_result
printf ' \n' > "$OUT/victim.txt"
expect 1 "single stray space" check_result
echo > "$OUT/victim.txt"
expect 0 "other window empty" check_result
echo x > "$OUT/victim.txt"
expect 1 "stray input" check_result
SCENARIO=pimfocus
echo pimfocus > "$OUT/ready.txt"
rm "$OUT/typed.txt"
echo input > "$OUT/unexpected.txt"
expect 1 "edited field without submission" check_result
rm "$OUT/unexpected.txt"
expect 0 "PIM field untouched" check_result
printf '%s\n' /secureDesktop n >> "$OUT/argv.txt"
expect 1 "desktop override" check_result

# Check that a missing dialog or an unconfirmed focus switch cannot count as a clean test.
# The other window has the ID 16 (0x10); xprop replays a prepared record of the active window.
SCENARIO=steal
export PATH="$OUT:$PATH"
cat > "$OUT/xdotool" <<'EOF'
#!/bin/bash
case "$*" in
    *"Enter password"*) [[ ! -e "${0%/*}/no-dialog" ]] ;;
    *VICTIM*) echo 16 ;;
esac
EOF
cat > "$OUT/xprop" <<'EOF'
#!/bin/bash
cat "${0%/*}/focus-events"
sleep 5
EOF
chmod +x "$OUT/xdotool" "$OUT/xprop"
active() { printf '_NET_ACTIVE_WINDOW(WINDOW): window id # %s\n' "$@" > "$OUT/focus-events"; }
touch "$OUT/no-dialog"
active 0x10
expect 1 "test dialog missing" switch_focus
rm "$OUT/no-dialog"
active 0x1
expect 1 "focus switch not recorded" switch_focus
active 0x1 0x10
expect 0 "focus switch recorded" switch_focus
active 0x1 0x10 0x2
expect 0 "focus taken back right after the switch" switch_focus

# Input before the active window is reported again must fail, even if it is the right password.
SCENARIO=noactive
touch "$OUT/vc/no-active-window"
printf '%s\n' "$SECRET" > "$OUT/vc/typed.txt"
expect 1 "typed while no active window was reported" switch_focus
rm "$OUT/vc/typed.txt"
expect 0 "waited for the active window" switch_focus

# Run the actual suite against controlled child scripts, including mixed outcomes.
cp "$HERE/run_all_e2e.sh" "$OUT/"
export RUNS="$OUT/logs"
echo 'echo "RESULT: PASS"' > "$OUT/e2e.sh"
cp "$OUT/e2e.sh" "$OUT/wine_e2e.sh"
expect 0 "all children pass" bash "$OUT/run_all_e2e.sh"
echo 'echo "RESULT: PASS"' >> "$OUT/wine_e2e.sh"
expect 1 "duplicate PASS lines" bash "$OUT/run_all_e2e.sh"
cp "$OUT/e2e.sh" "$OUT/wine_e2e.sh"
echo 'exit 7' >> "$OUT/e2e.sh"
expect 1 "printed PASS with failing exit" bash "$OUT/run_all_e2e.sh"
echo 'echo "RESULT: FAIL"' > "$OUT/e2e.sh"
expect 1 "printed FAIL with zero exit" bash "$OUT/run_all_e2e.sh"
echo 'echo "RESULT: PASS"' >> "$OUT/e2e.sh"
expect 1 "conflicting results" bash "$OUT/run_all_e2e.sh"
echo 'exit 0' > "$OUT/e2e.sh"
expect 1 "missing result with zero exit" bash "$OUT/run_all_e2e.sh"
