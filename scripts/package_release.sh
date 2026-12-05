#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RAW_VERSION="${1:-}"
if [[ -z "$RAW_VERSION" ]]; then
    RAW_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/Resources/Info.plist")"
fi
VERSION="${RAW_VERSION#v}"

RELEASE_DIR="$ROOT_DIR/build/release"
ARCHIVE_NAME="TopSwitch-${VERSION}.zip"
ARCHIVE_PATH="$RELEASE_DIR/$ARCHIVE_NAME"
SHA_PATH="$ARCHIVE_PATH.sha256"

mkdir -p "$RELEASE_DIR"
rm -f "$ARCHIVE_PATH" "$SHA_PATH"

echo "==> 开始打包 TopSwitch v${VERSION} (Universal Binary)..."
TOPSWITCH_UNIVERSAL=1 TOPSWITCH_VERSION="$VERSION" "$ROOT_DIR/scripts/build_app.sh"

echo "==> 压缩为 $ARCHIVE_PATH..."
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$ROOT_DIR/build/TopSwitch.app" "$ARCHIVE_PATH"

echo "==> 计算 SHA-256 校验值..."
(
    cd "$RELEASE_DIR"
    shasum -a 256 "$ARCHIVE_NAME" > "$ARCHIVE_NAME.sha256"
)

SHA256="$(awk '{print $1}' "$SHA_PATH")"
echo ""
echo "✅ 发布包已生成：$ARCHIVE_PATH"
echo "   SHA-256：$SHA256"
echo "   提示：可执行 ./scripts/update_cask.sh \"$VERSION\" \"$SHA256\" 更新 Homebrew Cask"
