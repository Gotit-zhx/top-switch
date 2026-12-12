#!/bin/bash
# 只在临时包中构建识别器与回放入口，不加载应用或投递系统输入。
set -euo pipefail
cd "$(dirname "$0")/.."
package=$(mktemp -d "${TMPDIR:-/tmp}/topswitch-endurance.XXXXXXXX")
trap 'rm -rf "$package"' EXIT
mkdir -p .build/experience
cp Package.swift "$package/"
cp -R Sources "$package/"
cp Tests/Experience/Endurance.swift "$package/Sources/TopSwitchTests/main.swift"
swift run --package-path "$package" -c release TopSwitchTests | tee .build/experience/endurance.log
