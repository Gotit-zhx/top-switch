#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="TopSwitch"
BUNDLE_ID="com.topswitch.app"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
TMP_ICNS="$BUILD_DIR/AppIcon.icns"
SWIFT_MODULE_CACHE="$ROOT_DIR/.build/swift-module-cache"
CLANG_MODULE_CACHE="$ROOT_DIR/.build/clang-cache"

mkdir -p "$BUILD_DIR" "$SWIFT_MODULE_CACHE" "$CLANG_MODULE_CACHE"
rm -rf "$BUILD_DIR/AppIcon.iconset"

echo "==> [1/4] 编译 Release 版本 $APP_NAME..."
CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
swift build -c release \
    --package-path "$ROOT_DIR" \
    --disable-sandbox \
    --scratch-path "$ROOT_DIR/.build" \
    -Xswiftc -module-cache-path -Xswiftc "$SWIFT_MODULE_CACHE" \
    --product "$APP_NAME"

BINARY_PATH="$ROOT_DIR/.build/release/$APP_NAME"
if [[ ! -f "$BINARY_PATH" ]]; then
    echo "错误：未找到编译产物 $BINARY_PATH" >&2
    exit 1
fi

echo "==> [2/4] 使用 ImageIO 生成多分辨率应用图标 AppIcon.icns..."
rm -f "$TMP_ICNS"
CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
swift -module-cache-path "$SWIFT_MODULE_CACHE" \
    "$ROOT_DIR/scripts/generate_icon.swift" "$TMP_ICNS"

echo "==> [3/4] 组装 $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BINARY_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$TMP_ICNS" "$RESOURCES_DIR/AppIcon.icns"
rm -f "$TMP_ICNS"
printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

echo "==> [4/4] 执行 Ad-Hoc 代码签名与校验..."
/usr/bin/codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo ""
echo "✅ 构建完成：$APP_BUNDLE"
