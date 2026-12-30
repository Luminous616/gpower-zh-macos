#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gp-test.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
source_app=${1:?Pass the path to the official G*Power.app}
if [[ "$source_app" != official && -z "${GP_ARCH:-}" ]]; then
    if [[ $(plutil -extract CFBundleShortVersionString raw -o - "$source_app/Contents/Info.plist") == 3.1.9.6 ]]; then
        export GP_ARCH=x86_64
    fi
fi
export GP_QA_DIR=${GP_QA_DIR:-"$tmp/screenshots"}
mkdir -p "$GP_QA_DIR"
for lang in en zh; do
    ./build.sh "qa-$lang" "$tmp/$lang"
    cli="$tmp/$lang/Installer.app/Contents/MacOS/GPowerZH"
    app=$("$cli" --install "$source_app" "$tmp/apps")
    exe=$(/usr/bin/plutil -extract CFBundleExecutable raw -o - "$app/Contents/Info.plist")
    /usr/bin/arch "-${GP_ARCH:-$(uname -m)}" "$app/Contents/MacOS/$exe" >"$tmp/$lang.log"
    cp "$tmp/$lang.log" "$GP_QA_DIR/$lang.log"
done
python3 tests/verify.py "$tmp/en.log" "$tmp/zh.log" zh-Hans/Localizable.json
