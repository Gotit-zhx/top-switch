#!/usr/bin/env bash
# Validate an actual distribution image without writing to /Applications.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT_DIR"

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
    local rc=0
    if [[ "$attached" == 1 ]]; then
        hdiutil detach "$volume" -quiet || hdiutil detach "$volume" -force -quiet || rc=1
    fi
    rm -rf "$work"
    return "$rc"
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
min_macos="$(plutil -extract LSMinimumSystemVersion raw "$ROOT_DIR/Resources/Info.plist")"

test -x "$binary"
plutil -lint "$plist"
[[ "$(plutil -extract CFBundleIdentifier raw "$plist")" == com.topswitch.app ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$plist")" == "$version" ]]
[[ "$(plutil -extract LSMinimumSystemVersion raw "$plist")" == "$min_macos" ]]

read -ra archs <<< "$(lipo -archs "$binary")"
for cpu in arm64 x86_64; do
    found=0
    for arch in "${archs[@]}"; do
        if [[ "$arch" == "$cpu" ]]; then
            found=1
            break
        fi
    done
    [[ "$found" == 1 ]]
    info="$(xcrun vtool -arch "$cpu" -show-build "$binary")"
    min="$(awk '$1=="minos"{print $2}' <<<"$info")"
    sdk="$(awk '$1=="sdk"{print $2}' <<<"$info")"
    [[ "$min" == "$min_macos" && "${sdk%%.*}" -ge 26 ]]
    echo "PASS $cpu · SDK $sdk · minimum macOS $min"
done

for icon in AppIcon.icns AppIconMono.icns AppIconDark.icns; do
    test -s "$resources/$icon"
done
if [[ "${TOPSWITCH_REQUIRE_GLASS:-0}" == 1 ]]; then
    test -s "$resources/Assets.car"
    [[ "$(plutil -extract CFBundleIconName raw "$plist")" == AppIcon ]]
    echo "PASS Layered app icon catalog"
fi

lproj_count=0
for lproj_dir in "$ROOT_DIR"/Sources/TopSwitchCore/Resources/*.lproj; do
    [[ -d "$lproj_dir" ]] || continue
    lang="$(basename "$lproj_dir" .lproj)"
    strings="$(find "$resources/TopSwitch_TopSwitchCore.bundle" -ipath "*/$lang.lproj/Localizable.strings" -print -quit)"
    test -s "$strings"
    plutil -lint "$strings"
    lproj_count=$((lproj_count + 1))
done
[[ "$lproj_count" -gt 0 ]]
echo "PASS TopSwitch $version · signature, bundle, executable, icons and $lproj_count localizations"

# Only disposable GitHub-hosted runners may exercise first launch of the actual product.
if [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted && "${GITHUB_ACTIONS:-}" == true ]]; then
    swift "$ROOT_DIR/Tests/Install/InstalledLaunch.swift" "$binary"
fi
