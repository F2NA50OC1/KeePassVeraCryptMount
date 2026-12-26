#!/bin/bash
# Run every scenario. Preserve the child exit status independently of its printed result.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
DIST=${DIST:-$(cd "$HERE/../.." && pwd)/dist}   # update-check build: DIST=$PWD/dist/update-check
RUNS=${RUNS:-/tmp/kpvcm-runs}
mkdir -p "$RUNS"
R=$(mktemp -d "$RUNS/run.XXXXXXXX")
echo "Test logs in $R"
failed=0

run() {
    local platform=$1 format=$2 scenario=$3 script=e2e.sh status=0 result
    local out="$R/${1}_${2}_$3"
    if [[ "$platform" == wine ]]; then script=wine_e2e.sh; fi

    timeout --kill-after=10s 240s bash "$HERE/$script" "$DIST/KeePassVeraCryptMount.$format" "$out" "$scenario" > "$out.log" 2>&1 || status=$?
    result=$(grep '^RESULT:' "$out.log" || true)
    if [[ $status != 0 || "$result" != "RESULT: PASS" ]]; then
        failed=1
        printf '%-26s FAIL (exit %s, see %s.log)\n' "$platform $format $scenario" "$status" "$out"
    else
        printf '%-26s PASS\n' "$platform $format $scenario"
    fi
}

# Tests run sequentially, each with its own disposable output directory.
export ENTRY_DY=${ENTRY_DY:-62}
for scenario in normal nowindow msgbox noactive notitle noxdotool steal stealrand atoff; do
    run linux dll "$scenario"
done
run linux plgx normal
run linux plgx nowindow
for scenario in normal nowindow msgbox tokenpin pimfocus steal stealrand; do
    run wine dll "$scenario"
done
run wine plgx normal
exit "$failed"
