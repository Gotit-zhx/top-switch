#!/usr/bin/env bash
# 运行 120 Hz 识别器耐力与稳定性回归测试（默认全量 8 小时等效加速回放 + 实时节奏校验）。
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SWIFT_MODULE_CACHE="$ROOT_DIR/.build/swift-module-cache"
CLANG_MODULE_CACHE="$ROOT_DIR/.build/clang-cache"
mkdir -p "$SWIFT_MODULE_CACHE" "$CLANG_MODULE_CACHE" "$ROOT_DIR/.build/experience"

TOPSWITCH_ENDURANCE="${TOPSWITCH_ENDURANCE:-1}" \
CLANG_MODULE_CACHE_PATH="$CLANG_MODULE_CACHE" \
swift test -c release \
    --package-path "$ROOT_DIR" \
    --disable-sandbox \
    --enable-swift-testing \
    --disable-xctest \
    --scratch-path "$ROOT_DIR/.build" \
    --filter EnduranceTests | tee "$ROOT_DIR/.build/experience/endurance.log"
