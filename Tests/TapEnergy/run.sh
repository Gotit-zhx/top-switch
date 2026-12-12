#!/bin/bash
# 只在临时副本中运行。保留真实的工作线程、CFRunLoop、定时器，用本地空端口替换全局监听。
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src="$here/../../Sources/TopSwitchCore"
work=$(mktemp -d "${TMPDIR:-/tmp}/topswitch-tap.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
cp "$src"/*.swift .
sed -e 's/CGEvent\.tap/LocalTap.tap/g' \
    -e 's/AXIsProcessTrusted()/LocalTap.authorized/g' \
    -e 's/trigger\.isPhysicallyHeld()/LocalTap.held(trigger)/g' \
    -e 's/EventTapOrderInspector.currentSystemTaps()/LocalTap.taps/g' \
    -e 's/CFRunLoopRun()/LocalTap.beforeRun(); CFRunLoopRun()/' \
    -e '/let thread = Thread { /a\
            LocalTap.enterThread()\
            defer { LocalTap.exitThread() }
' "$src/EventTapService.swift" > EventTapService.swift
if grep -Eq 'CGEvent\.tap|trigger\.isPhysicallyHeld|AXIsProcessTrusted\(|EventTapOrderInspector\.currentSystemTaps' EventTapService.swift ||
   ! grep -Fq 'LocalTap.enterThread()' EventTapService.swift; then
    echo 'Check test adapters.' >&2
    exit 2
fi
cat "$here/../Experience/EventProbe.swift" "$here/Probe.swift" >> EventTapService.swift
cat > main.swift <<'SWIFT'
import Foundation
extension Bundle { static var module: Bundle { .main } }
EventTapService.runEnergyScenarios()
SWIFT
swiftc -package-name TopSwitch ./*.swift -o Probe
./Probe
