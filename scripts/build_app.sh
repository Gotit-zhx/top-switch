#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT_DIR/scripts/macos_sdk.sh"
APP_NAME="TopSwitch"
BUNDLE_ID="com.topswitch.app"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
SWIFT_MODULE_CACHE="$ROOT_DIR/.build/swift-module-cache"
CLANG_MODULE_CACHE="$ROOT_DIR/.build/clang-cache"
UNIVERSAL="${TOPSWITCH_UNIVERSAL:-0}"
VERSION_OVERRIDE="${TOPSWITCH_VERSION:-}"
SIGN_IDENTITY="${TOPSWITCH_SIGN_IDENTITY:--}"
SIGN_KEYCHAIN="${TOPSWITCH_SIGN_KEYCHAIN:-}"
SIGN_REQUIREMENTS="${TOPSWITCH_SIGN_REQUIREMENTS:-}"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

mkdir -p "$BUILD_DIR" "$SWIFT_MODULE_CACHE" "$CLANG_MODULE_CACHE"
# 阻止 Spotlight 索引本地构建产物目录，避免系统 App 列表出现重复的 TopSwitch 图标
touch "$BUILD_DIR/.metadata_never_index"

ARCH_ARGS=()
if [[ "$UNIVERSAL" == "1" ]]; then
    ARCH_ARGS=(--arch arm64 --arch x86_64)
    echo "==> [1/4] 编译 Universal Binary (arm64 + x86_64) Release 版本 $APP_NAME..."
else
    echo "==> [1/4] 编译 Release 版本 $APP_NAME..."
fi

CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
swift build -c release "${sdk_args[@]}" \
    ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} \
    --package-path "$ROOT_DIR" \
    --disable-sandbox \
    --scratch-path "$ROOT_DIR/.build" \
    -Xswiftc -module-cache-path -Xswiftc "$SWIFT_MODULE_CACHE" \
    --product "$APP_NAME"

BIN_DIR="$(
    CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
    swift build -c release "${sdk_args[@]}" \
        ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} \
        --package-path "$ROOT_DIR" \
        --disable-sandbox \
        --scratch-path "$ROOT_DIR/.build" \
        -Xswiftc -module-cache-path -Xswiftc "$SWIFT_MODULE_CACHE" \
        --show-bin-path
)"
BINARY_PATH="$BIN_DIR/$APP_NAME"
if [[ ! -f "$BINARY_PATH" ]]; then
    echo "错误：未找到编译产物 $BINARY_PATH" >&2
    exit 1
fi

verify_linked_sdk "$BINARY_PATH"

echo "==> [2/4] 生成标准、深色与单色模板图标（1x 和 2x）..."
ICON_DIR="$(mktemp -d "${TMPDIR:-/tmp}/topswitch-icons.XXXXXXXX")"
trap 'rm -rf "$ICON_DIR"' EXIT
CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
swift -module-cache-path "$SWIFT_MODULE_CACHE" \
    "$ROOT_DIR/scripts/generate_icon.swift" "$ICON_DIR/AppIcon.icns" --variants

echo "==> [3/4] 组装 $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BINARY_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
# 剥离本地非导出调试符号，缩小二进制体积与常驻内存页占用
/usr/bin/strip -x "$MACOS_DIR/$APP_NAME" || true
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
if [[ -n "$VERSION_OVERRIDE" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION_OVERRIDE" "$CONTENTS_DIR/Info.plist"
fi
cp "$ICON_DIR"/AppIcon{,Dark,Mono}.icns "$RESOURCES_DIR/"
# Keep the hand-tuned ICNS family for legacy Macs and in-app branding.
# On Xcode 26+, let the system render the layered icon for Dock and Finder.
if [[ "${sdk_version%%.*}" -ge 26 ]] && xcrun -f actool >/dev/null 2>&1; then
    mkdir -p "$ICON_DIR/assets"
    xcrun actool "$ROOT_DIR/Resources/AppIcon.icon" --compile "$ICON_DIR/assets" \
        --app-icon AppIcon --target-device mac --platform macosx --minimum-deployment-target 13.0 \
        --output-partial-info-plist "$ICON_DIR/partial.plist" --warnings --errors
    test -s "$ICON_DIR/assets/Assets.car"
    cp "$ICON_DIR/assets/Assets.car" "$RESOURCES_DIR/"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$CONTENTS_DIR/Info.plist"
elif [[ "${TOPSWITCH_REQUIRE_GLASS:-0}" == 1 ]]; then
    echo "Release requires Xcode 26+ with actool for the layered app icon." >&2
    exit 1
else
    echo "Full Xcode unavailable. Using the standalone ICNS resources."
fi
# 复制 SwiftPM 多语言资源 Bundle（供 Bundle.module 加载各语种 .lproj/Localizable.strings）
CORE_RESOURCE_BUNDLE="$BIN_DIR/TopSwitch_TopSwitchCore.bundle"
if [[ ! -d "$CORE_RESOURCE_BUNDLE" ]]; then
    CORE_RESOURCE_BUNDLE="$(find "$ROOT_DIR/.build" -maxdepth 5 -type d -name 'TopSwitch_TopSwitchCore.bundle' -path '*/[Rr]elease/*' | head -n 1 || true)"
fi
if [[ -n "$CORE_RESOURCE_BUNDLE" && -d "$CORE_RESOURCE_BUNDLE" ]]; then
    cp -R "$CORE_RESOURCE_BUNDLE" "$RESOURCES_DIR/"
else
    echo "错误：未找到多语言资源包 TopSwitch_TopSwitchCore.bundle（已搜索 $BIN_DIR 及 $ROOT_DIR/.build）" >&2
    exit 1
fi
printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

echo "==> [4/4] 执行代码签名与校验..."
CODESIGN_ARGS=(--force --deep --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID")
if [[ -n "$SIGN_KEYCHAIN" ]]; then
    CODESIGN_ARGS+=(--keychain "$SIGN_KEYCHAIN")
fi
if [[ -n "$SIGN_REQUIREMENTS" ]]; then
    CODESIGN_ARGS+=(--requirements "$SIGN_REQUIREMENTS")
fi
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    echo "   使用持久化证书签名：$SIGN_IDENTITY"
else
    echo "   使用本地 Ad-Hoc 签名（如需跨版本保留辅助功能授权，请配置持久化签名证书）"
fi

/usr/bin/codesign "${CODESIGN_ARGS[@]}" "$APP_BUNDLE"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -u "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

echo ""
echo "✅ 构建完成：$APP_BUNDLE"
if command -v lipo >/dev/null 2>&1; then
    echo "   架构信息：$(lipo -info "$MACOS_DIR/$APP_NAME")"
fi
echo "   签名约束：$(/usr/bin/codesign -d -r - "$APP_BUNDLE" 2>&1 | grep 'designated =>' || true)"
