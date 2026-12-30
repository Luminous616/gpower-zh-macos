#!/bin/bash
# Test a release ZIP using an isolated destination. No copies go in ~/Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gp-install.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
(cd dist; shasum -a 256 -c SHA256SUMS)
ditto -x -k dist/GPower-ZH-macOS.zip "$tmp"
installer="$tmp/GPower 中文安装器.app"
codesign --verify --strict --deep --all-architectures "$installer"
cli="$installer/Contents/MacOS/GPowerZH"
source_app=${1:-official}
test -x "$cli"
app=$("$cli" --install "$source_app" "$tmp/test 目录")
codesign --verify --strict --deep --all-architectures "$app"
test -s "$app/Contents/Resources/GPLocalization.plist"
test "$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" = io.github.luminous616.gpower.zh
file "$app/Contents/MacOS/GPower 中文版"
if "$cli" --install "$installer" "$tmp/invalid"; then exit 1; fi
test ! -e "$tmp/invalid/GPower 中文版.app"
printf 'PASS: signed installer, installed app, unknown input rejected\n'
