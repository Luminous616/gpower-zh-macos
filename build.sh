#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gp-build.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
qa=0
en=0
case "${1:-release}" in
    release) out="$PWD/dist" ;;
    qa-en) qa=1; en=1; out=${2:?output directory required} ;;
    qa-zh) qa=1; out=${2:?output directory required} ;;
    *) echo 'Usage: ./build.sh [release | qa-en DIR | qa-zh DIR]' >&2; exit 2 ;;
esac

app="$tmp/GPower 中文安装器.app"
contents="$app/Contents"
lib="$contents/Frameworks/ZH.dylib"
mkdir -p "$contents/Frameworks" "$contents/MacOS" "$contents/Resources" "$out"
cp src/Info.plist "$contents/Info.plist"
cp zh-Hans/Localizable.json "$contents/Resources/"
flags=(-arch arm64 -arch x86_64 -mmacosx-version-min=12.0 -fobjc-arc -Os -Wall -Wextra
       -Wno-deprecated-declarations -DQA=$qa -DENGLISH=$en -framework Cocoa -Itests)
xcrun clang "${flags[@]}" -dynamiclib -install_name '@executable_path/../Frameworks/ZH.dylib' \
    src/Localization.m -o "$lib"
xcrun clang "${flags[@]}" src/Installer.m src/InstallerUI.m src/Resources.m src/Edition.m \
    -o "$contents/MacOS/GPowerZH"
codesign --force --sign - --timestamp=none "$lib"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --all-architectures "$app"
if [[ "$qa" == 1 ]]; then
    ditto "$app" "$out/Installer.app"
else
    zip=GPower-ZH-macOS.zip
    ditto -c -k --keepParent --norsrc "$app" "$tmp/$zip"
    mv "$tmp/$zip" "$out/$zip"
    (cd "$out"; shasum -a 256 "$zip" | tee SHA256SUMS)
fi
