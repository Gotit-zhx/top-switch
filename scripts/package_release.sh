#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RAW_VERSION="${1:-}"
if [[ -z "$RAW_VERSION" ]]; then
    RAW_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/Resources/Info.plist")"
fi
VERSION="${RAW_VERSION#v}"

RELEASE_DIR="$ROOT_DIR/build/release"
STAGING_DIR="$RELEASE_DIR/dmg-staging"
DMG_NAME="TopSwitch-${VERSION}.dmg"
DMG_PATH="$RELEASE_DIR/$DMG_NAME"
SHA_PATH="$DMG_PATH.sha256"

mkdir -p "$RELEASE_DIR"
rm -rf "$STAGING_DIR" "$DMG_PATH" "$SHA_PATH"

echo "==> 开始打包 TopSwitch v${VERSION} (Universal Binary DMG)..."
TOPSWITCH_UNIVERSAL=1 TOPSWITCH_VERSION="$VERSION" "$ROOT_DIR/scripts/build_app.sh"

echo "==> 准备 DMG 镜像目录（包含 TopSwitch.app 与 Applications 快捷方式）..."
mkdir -p "$STAGING_DIR"
cp -R "$ROOT_DIR/build/TopSwitch.app" "$STAGING_DIR/TopSwitch.app"
ln -s /Applications "$STAGING_DIR/Applications"

echo "==> 使用 hdiutil 生成压缩镜像 $DMG_PATH..."
/usr/bin/hdiutil create \
    -volname "TopSwitch ${VERSION}" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

rm -rf "$STAGING_DIR"

# 清理中间生成的 build/TopSwitch.app 并注销 LaunchServices，避免本地打包后在 App 列表出现重复图标
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -u "$ROOT_DIR/build/TopSwitch.app" >/dev/null 2>&1 || true
fi
rm -rf "$ROOT_DIR/build/TopSwitch.app"

echo "==> 计算 SHA-256 校验值..."
(
    cd "$RELEASE_DIR"
    shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256"
)

SHA256="$(awk '{print $1}' "$SHA_PATH")"
echo ""
echo "✅ DMG 发布包已生成：$DMG_PATH"
echo "   SHA-256：$SHA256"
echo "   提示：可执行 ./scripts/update_cask.sh \"$VERSION\" \"$SHA256\" 更新 Homebrew Cask"
