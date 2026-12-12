#!/bin/bash
# Validate an actual distribution image without writing to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?Usage: scripts/test_install.sh VERSION [dmg-directory]}"
directory="${2:-build/release}"
image="TopSwitch-$version.dmg"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
file="$directory/$image"
expected="$(awk 'NR==1 {print $1}' "$file.sha256")"
[[ "$expected" =~ ^[[:xdigit:]]{64}$ ]]
[[ "$(shasum -a 256 "$file" | cut -c1-64)" == "$expected" ]]
echo "PASS SHA-256 $expected"
hdiutil verify "$file" -quiet
work="$(mktemp -d "${TMPDIR:-/tmp}/topswitch-install.XXXXXXXX")"
volume="$work/image"
attached=0
cleanup() {
    if [[ "$attached" == 1 ]]; then hdiutil detach "$volume" -quiet || return 1; fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$volume" "$work/Applications"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$volume" "$file" -quiet
attached=1
[[ "$(readlink "$volume/Applications")" == /Applications ]]
app="$work/Applications/TopSwitch.app"
ditto "$volume/TopSwitch.app" "$app"
hdiutil detach "$volume" -quiet
attached=0
echo "PASS DMG mounted, copied to fresh Applications directory and detached"
codesign --verify --deep --strict --all-architectures "$app"
binary="$app/Contents/MacOS/TopSwitch"
plist="$app/Contents/Info.plist"
resources="$app/Contents/Resources"
test -x "$binary"
plutil -lint "$plist"
[[ "$(plutil -extract CFBundleIdentifier raw "$plist")" == com.topswitch.app ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$plist")" == "$version" ]]
[[ "$(plutil -extract LSMinimumSystemVersion raw "$plist")" == 13.0 ]]
archs="$(lipo -archs "$binary")"
for cpu in arm64 x86_64; do
    [[ " $archs " == *" $cpu "* ]]
    info="$(xcrun vtool -arch "$cpu" -show-build "$binary")"
    min="$(awk '$1=="minos"{print $2}' <<<"$info")"
    sdk="$(awk '$1=="sdk"{print $2}' <<<"$info")"
    [[ "$min" == 13.0 && "${sdk%%.*}" -ge 26 ]]
    echo "PASS $cpu · SDK $sdk · minimum macOS $min"
done
for file in AppIcon.icns AppIconMono.icns AppIconDark.icns; do test -s "$resources/$file"; done
if [[ "${TOPSWITCH_REQUIRE_GLASS:-0}" == 1 ]]; then
    test -s "$resources/Assets.car"
    [[ "$(plutil -extract CFBundleIconName raw "$plist")" == AppIcon ]]
    echo "PASS Layered app icon catalog"
fi
for lang in en zh-Hans; do
    strings="$(find "$resources/TopSwitch_TopSwitchCore.bundle" -ipath "*/$lang.lproj/Localizable.strings" -print -quit)"
    test -s "$strings"
    plutil -lint "$strings"
done
echo "PASS TopSwitch $version · signature, bundle, executable, icons and localizations"
# Only disposable GitHub-hosted runners may exercise first launch of the actual product.
if [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted && "${GITHUB_ACTIONS:-}" == true ]]; then
    swift Tests/Experience/InstalledLaunch.swift "$binary"
fi
