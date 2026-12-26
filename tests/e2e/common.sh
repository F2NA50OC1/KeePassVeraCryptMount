#!/bin/bash
# Shared by the Linux and Wine tests. Only ever use the synthetic test database.
SECRET='S3cret pass! with spaces & "quotes"'

fail() {
    echo "RESULT: FAIL ($1)"
    exit 1
}

# Each run owns a fresh folder. Stale test files could make a broken launch pass.
prepare_case() {
    [[ -f "$PLUGIN" && -f "$TESTS" && -f "$KPSRC/KeePass.exe" ]] || fail "missing plugin, tests or KeePass"
    mkdir -p "$(dirname "$OUT")"
    mkdir "$OUT" || fail "use a new output directory"
    OUT=$(cd "$OUT" && pwd)
    mkdir "$OUT/home"
}

cleanup() {
    if [[ -n "$VICTIM_PID" ]]; then kill "$VICTIM_PID" 2>/dev/null || true; fi
    if [[ -n "$KPID" ]]; then kill "$KPID" 2>/dev/null || true; fi
    if [[ $1 == wine ]]; then wineserver -k 2>/dev/null || true; fi
    if [[ -n "$WMPID" ]]; then kill "$WMPID" 2>/dev/null || true; fi
    kill "$XPID" 2>/dev/null || true
    wait "$XPID" 2>/dev/null || true
}

start_display() {
    VICTIM_PID=""; WMPID=""; KPID=""
    Xvfb "$DISP" -nolisten tcp -screen 0 1280x900x24 >"$OUT/xvfb.log" 2>&1 &
    XPID=$!
    trap 'cleanup "$PLATFORM"' EXIT
    sleep 1.5
    kill -0 "$XPID" 2>/dev/null || fail "Xvfb failed to start"
    export DISPLAY=$DISP
    openbox >"$OUT/openbox.log" 2>&1 &
    WMPID=$!
    sleep 1
    kill -0 "$WMPID" 2>/dev/null || fail "openbox failed to start"
    case "$SCENARIO" in
        nowindow|steal|stealrand)
            # Prove this display can record a keystroke and a space before testing for no input.
            open_receiver "$OUT/control.txt"
            timeout 3s xdotool key x space || fail "could not type the test characters"
            submit_receiver
            printf 'x \n' | cmp -s - "$OUT/control.txt" || fail "receiver missed the test characters"
            open_receiver "$OUT/victim.txt"
            ;;
    esac
}

open_receiver() {
    zenity --entry --title="VICTIM" --text="Test input only" > "$1" &
    VICTIM_PID=$!
    timeout 5s xdotool search --sync --onlyvisible --name '^VICTIM$' windowactivate --sync ||
        fail "other window failed to start"
}

# Press Enter in the window with this title, so that its process reports the input and ends.
submit_window() {
    # A chained 'key Return' would target the search result via XSendEvent, which
    # Zenity can ignore. Start a fresh xdotool command to type into the active window.
    timeout 3s xdotool search --onlyvisible --name "$1" windowactivate --sync ||
        fail "could not activate the window: $1"
    timeout 3s xdotool key Return || fail "could not submit the window: $1"
    timeout 4s tail --pid="$2" -s 0.1 -f /dev/null || fail "window did not close after Enter: $1"
}

submit_receiver() {
    submit_window '^VICTIM$' "$VICTIM_PID"
    wait "$VICTIM_PID" || fail "other window did not report its input"
    VICTIM_PID=""
}

# Run focus changes in the test process so a missing dialog or failed switch fails the test.
# KeePass or the plugin can take the focus back within milliseconds (KeePass' warning after an
# aborted Auto-Type, or the plugin bringing VeraCrypt back), so the switch is confirmed from a
# record of every change of the active window, not from a later check of the active window.
switch_focus() {
    local delay=0.05 other hex spy
    case "$SCENARIO" in
        noactive)
            # One second after the password window appeared, the active window is reported again.
            timeout 10s xdotool search --sync --onlyvisible --name 'Enter password for .*test volume' >/dev/null ||
                fail "password dialog missing"
            sleep 1
            [[ ! -s "$OUT/vc/typed.txt" ]] || fail "typed while no active window was reported"
            rm "$OUT/vc/no-active-window"
            return 0
            ;;
        nowindow|steal|stealrand) ;;
        *) return 0 ;;
    esac
    other=$(xdotool search --onlyvisible --name '^VICTIM$' | head -1)
    [[ -n "$other" ]] || fail "other window missing"
    hex=$(printf '0x%x' "$other")
    xprop -root -spy _NET_ACTIVE_WINDOW > "$OUT/focus.log" 2>&1 &
    spy=$!
    case "$SCENARIO" in
        nowindow) delay=0.3 ;;
        steal|stealrand)
            timeout 10s xdotool search --sync --onlyvisible --name 'Enter password for .*test volume' >/dev/null ||
                fail "password dialog missing"
            if [[ "$SCENARIO" == stealrand ]]; then
                delay=$(python3 -c 'import random; print(round(random.uniform(0, 1.2), 3))')
                echo "$delay" > "$OUT/delay.txt"
            fi
            ;;
    esac
    sleep "$delay"
    timeout 3s xdotool windowactivate "$other" || fail "could not switch to the other window"
    for _ in $(seq 1 20); do
        grep -q "# $hex\$" "$OUT/focus.log" && break
        sleep 0.1
    done
    kill "$spy" 2>/dev/null || true
    wait "$spy" 2>/dev/null || true
    grep -q "# $hex\$" "$OUT/focus.log" || fail "could not switch to the other window"
}

capture_result() {
    switch_focus
    # Allow the full 10-second Auto-Type timeout before inspecting negative cases.
    sleep 14
    import -window root "$OUT/3_after.png" 2>/dev/null
    xdotool search --onlyvisible --name '.' getwindowname %@ 2>/dev/null | sort -u > "$OUT/windows.txt"
    case "$PLATFORM/$SCENARIO" in
        linux/notitle|linux/noxdotool|linux/atoff)
            [[ ! -s "$OUT/vc/typed.txt" ]] || fail "unexpected Auto-Type"
            if [[ "$SCENARIO" != atoff ]]; then
                # Ctrl+C in a message box copies its text.
                timeout 3s xdotool search --onlyvisible --name '^KeePass$' windowactivate --sync ||
                    fail "message missing"
                timeout 3s xdotool key ctrl+c
                sleep 0.5
                timeout 3s xsel --clipboard --output > "$OUT/message.txt" || fail "could not read the message"
            fi
            # Submit the prompt to see input that was not followed by an Enter.
            submit_window 'Enter password for .*test volume' "$(<"$OUT/vc/pid.txt")"
            ;;
    esac
    if [[ -n "$VICTIM_PID" ]]; then
        submit_receiver
    fi
}

# Compare the full argument list for Program.MakeTestDatabase, including the volume.
check_result() {
    local files=$OUT
    local -a expected
    case "$PLATFORM" in
        linux)
            files="$OUT/vc"
            expected=(--background-task --mount-options=ro --pim=485 --hash=sha512 "$files/test volume.hc")
            ;;
        wine)
            expected=(/q background /m ro /pim 485 /hash sha512 /v 'C:\vc\test volume.hc')
            ;;
        *) fail "unknown platform" ;;
    esac
    [[ -s "$files/argv.txt" ]] || fail "missing VeraCrypt arguments"
    printf '%s\n' "${expected[@]}" | cmp -s - "$files/argv.txt" || fail "unexpected VeraCrypt arguments"

    if [[ "$PLATFORM" == wine ]]; then
        local dialog=$SCENARIO
        case "$SCENARIO" in normal|steal|stealrand) dialog=password ;; esac
        [[ -f "$files/ready.txt" && $(<"$files/ready.txt") == "$dialog" ]] || fail "wrong or missing test dialog"
        [[ ! -s "$files/pim.txt" && ! -s "$files/unexpected.txt" ]] || fail "input in a protected field"
    fi
    case "$SCENARIO" in
        nowindow|steal|stealrand)
            # A real empty submission is one newline. A file opened but never written is zero bytes.
            [[ -s "$OUT/victim.txt" ]] || fail "missing output from the other window"
            printf '\n' | cmp -s - "$OUT/victim.txt" || fail "input reached the other window"
            ;;
    esac
    case "$PLATFORM/$SCENARIO" in
        linux/normal|wine/normal)
            [[ -s "$files/typed.txt" && $(<"$files/typed.txt") == "$SECRET" ]] || fail "password mismatch"
            ;;
        linux/noactive)
            [[ -s "$OUT/unanswered.txt" ]] || fail "active window not queried"
            [[ -s "$files/typed.txt" && $(<"$files/typed.txt") == "$SECRET" ]] || fail "password mismatch"
            ;;
        linux/notitle)
            [[ -s "$OUT/unanswered.txt" ]] || fail "window title not queried"
            printf '\n' | cmp -s - "$files/typed.txt" || fail "unexpected Auto-Type"
            grep -Fqs "could not confirm" "$OUT/message.txt" || fail "message about the password window missing"
            ;;
        linux/noxdotool)
            printf '\n' | cmp -s - "$files/typed.txt" || fail "unexpected Auto-Type"
            grep -Fqs "could not run 'xdotool'" "$OUT/message.txt" || fail "message about xdotool missing"
            ;;
        linux/atoff)
            printf '\n' | cmp -s - "$files/typed.txt" || fail "unexpected Auto-Type"
            ;;
        linux/msgbox|wine/msgbox)
            # The box records no input, but a space or Enter would have closed it.
            grep -Fqsx VeraCrypt "$OUT/windows.txt" || fail "message box was closed"
            ;;
        linux/nowindow|wine/nowindow|wine/tokenpin|wine/pimfocus)
            [[ ! -s "$files/typed.txt" ]] || fail "unexpected Auto-Type"
            ;;
        linux/steal|linux/stealrand|wine/steal|wine/stealrand)
            # Losing focus can stop a send. Any submitted password must be complete.
            [[ ! -s "$files/typed.txt" || $(<"$files/typed.txt") == "$SECRET" ]] || fail "partial password submitted"
            ;;
        *) fail "unknown scenario" ;;
    esac
    echo "RESULT: PASS"
}
