#!/usr/bin/env bash
# 运行应用层体验、无障碍、菜单、会话与离屏界面测试（纯 Swift Testing + DI 端口，零 sed/cat 源码改写）。
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SWIFT_MODULE_CACHE="$ROOT_DIR/.build/swift-module-cache"
CLANG_MODULE_CACHE="$ROOT_DIR/.build/clang-cache"
mkdir -p "$SWIFT_MODULE_CACHE" "$CLANG_MODULE_CACHE"

CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
swift test \
    --package-path "$ROOT_DIR" \
    --disable-sandbox \
    --enable-swift-testing \
    --disable-xctest \
    --scratch-path "$ROOT_DIR/.build" \
    --filter TopSwitchAppSuite
