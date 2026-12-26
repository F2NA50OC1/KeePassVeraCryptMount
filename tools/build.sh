#!/bin/bash
# Creates both plugin builds on Linux with Mono and the .NET SDK.
#   standard build      dist/KeePassVeraCryptMount.dll and .plgx: no update address
#   update-check build  dist/update-check/ (also as dist/KeePassVeraCryptMount-<version>-update-check.zip):
#                       KeePass reads version-info.txt from GitHub when it checks for updates
# Run it from anywhere:  bash tools/build.sh   (all paths below are relative to the repository root)
#
# Needs: the .NET SDK version in global.json, Mono (KeePass 2.62 creates PLGX packages without a display),
# python3 (header check, PLGX path check, address check, ZIP), and a KeePass 2.x folder in ./lib/KeePass
# (KeePass.exe from the portable ZIP of keepass.info). Output goes to ./dist.
# Steps and the release checklist: docs/MAINTAINING.md.
set -euo pipefail
cd "$(dirname "$0")/.."

KEEPASS_DIR="${KEEPASS_DIR:-$PWD/lib/KeePass}"
PLGX_MIN_KEEPASS="${PLGX_MIN_KEEPASS:-2.36}"   # first KeePass with Integration.AutoTypeAbortOnWindows (TypingSafeguards)
SRC=src/KeePassVeraCryptMount
OUT=dist
UPD=dist/update-check

rm -rf "$OUT" build/plgx
mkdir -p "$UPD" build/plgx

echo "== 0. Source files: license header, UTF-8 with BOM, CRLF (fix with: python3 tools/apply-headers.py)"
python3 -I tools/apply-headers.py --check

echo "== 1. version-info.txt (read by KeePass for the update-check build) matches AssemblyInfo.cs"
title=$(sed -n 's/^\[assembly: AssemblyTitle("\([^"]*\)")\].*/\1/p' "$SRC/Properties/AssemblyInfo.cs")
version=$(sed -n 's/^\[assembly: AssemblyFileVersion("\([^"]*\)")\].*/\1/p' "$SRC/Properties/AssemblyInfo.cs")
version=${version%.0}
if ! printf ':\n%s:%s\n:\n' "$title" "$version" | cmp -s - <(tr -d '\r' < version-info.txt); then
    echo "ERROR: version-info.txt must consist of the lines ':', '$title:$version' and ':'"; exit 1
fi

echo "== 2. DLLs (C# 5 language level enforced, same as KeePass' PLGX compiler)"
echo "   .NET SDK $(dotnet --version) (fixed by global.json: another version can change the DLL checksums)"
for update_check in false true; do
    dotnet build "$SRC/KeePassVeraCryptMount.csproj" -c Release --no-incremental -p:UpdateCheck=$update_check \
        -p:KeePassExe="$KEEPASS_DIR/KeePass.exe" -nologo -v:minimal
    dest=$OUT; if [[ $update_check == true ]]; then dest=$UPD; fi
    cp build/bin/KeePassVeraCryptMount/Release/KeePassVeraCryptMount.dll "$dest/"
done

echo "== 3. PLGX packages (packed by KeePass itself, from clean copies of the source folder)"
for package in standard update-check; do
    stage="$PWD/build/plgx/$package/KeePassVeraCryptMount"
    mkdir -p "$stage"
    # The plugin consists of .cs files and the .csproj only (no resources); extend this if that changes.
    (cd "$SRC" && find . -type f \( -name '*.cs' -o -name '*.csproj' \) -exec cp --parents {} "$stage/" \;)
    cp LICENSE "$stage/LICENSE"   # GPL v3 text, as in the repository
    dest=$OUT
    if [[ $package == update-check ]]; then
        # KeePass ignores MSBuild's DefineConstants when it compiles a PLGX. Define the symbol at
        # the top (after the UTF-8 BOM, see step 0) of every C# file, as -p:UpdateCheck=true does
        # for the DLL: neither the spelling of a directive nor a new file can change the result.
        dest=$UPD
        find "$stage" -name '*.cs' -print0 | while IFS= read -r -d '' f; do
            { printf '\xef\xbb\xbf#define UPDATE_CHECK\r\n'; tail -c +4 "$f"; } > "$f.tmp"
            mv "$f.tmp" "$f"
        done
    fi
    mono "$KEEPASS_DIR/KeePass.exe" --plgx-create "$stage" \
        --plgx-prereq-kp:"$PLGX_MIN_KEEPASS" --plgx-prereq-net:4.0
    plgx="build/plgx/$package/KeePassVeraCryptMount.plgx"
    test -f "$plgx" || { echo "PLGX was not created"; exit 1; }
    # KeePass writes the build time into the PLGX and ignores it when loading: remove it.
    python3 -I tools/plgx.py strip-time "$plgx"
    cp "$plgx" "$dest/"
done

echo "== 4. Check: no file in a PLGX may point outside the plugin folder"
for dest in "$OUT" "$UPD"; do
    python3 -I tools/plgx.py list "$dest/KeePassVeraCryptMount.plgx" | tee build/plgx/contents.txt
    if grep -E '^  file: (\.\.|/|\\|.*[/\\]\.\.[/\\])' build/plgx/contents.txt; then
        echo "ERROR: suspicious path in PLGX"; exit 1
    fi
done

echo "== 5. Check: only the update-check DLL contains the update address"
url=$(grep -o 'https://raw\.githubusercontent\.com/[^"]*' "$SRC/KeePassVeraCryptMountExt.cs") ||
    { echo "ERROR: no update address in $SRC/KeePassVeraCryptMountExt.cs"; exit 1; }
has_url() { python3 -I -c 'import sys; sys.exit(sys.argv[2].encode("utf-16-le") not in open(sys.argv[1], "rb").read())' "$1" "$url"; }
has_url "$UPD/KeePassVeraCryptMount.dll" || { echo "ERROR: update address missing"; exit 1; }
if has_url "$OUT/KeePassVeraCryptMount.dll"; then echo "ERROR: update address in the standard DLL"; exit 1; fi
echo "   $url"

echo "== 6. Update-check ZIP and checksums"
cp LICENSE "$UPD/"
(cd "$UPD" && sha256sum KeePassVeraCryptMount.dll KeePassVeraCryptMount.plgx > SHA256SUMS.txt)
zip="KeePassVeraCryptMount-$version-update-check.zip"
# Fixed file times: a ZIP stores the local time of the build machine otherwise.
python3 -I - "$UPD" "$OUT/$zip" <<'EOF'
import os, sys, zipfile
with zipfile.ZipFile(sys.argv[2], 'w') as z:
    for name in sorted(os.listdir(sys.argv[1])):
        info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        with open(os.path.join(sys.argv[1], name), 'rb') as f:
            z.writestr(info, f.read())
EOF
# The public list covers the three downloads. The ZIP carries its own list.
(cd "$OUT" && sha256sum KeePassVeraCryptMount.dll KeePassVeraCryptMount.plgx "$zip" | tee SHA256SUMS.txt)
