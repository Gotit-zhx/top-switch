#!/usr/bin/env bash
set -euo pipefail

# -O 全模块优化核心热路径微基准（不污染主工程 .build 目录）
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/topswitch-bench.XXXXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/BenchMain.swift" <<'SWIFT'
import CoreGraphics
import Darwin
import Foundation

extension Bundle {
    static var module: Bundle { .main }
}

@inline(__always)
private func threadCpuNanos() -> UInt64 {
    var ts = timespec()
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts)
    return UInt64(ts.tv_sec) &* 1_000_000_000 &+ UInt64(ts.tv_nsec)
}

@main
struct TopSwitchCoreBench {
    static func main() {
        let regions = MenuBarHitTester.regions(from: [
            ScreenDescriptor(
                cocoaFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 945),
                safeAreaTop: 37,
                statusBarThickness: 24
            ),
            ScreenDescriptor(
                cocoaFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
                visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1415),
                safeAreaTop: 0,
                statusBarThickness: 24
            )
        ])

        // 1. 菜单栏外滚动快速拒绝微基准（占日常滚动 99%+）
        let fastRejectN = 500_000
        var hits = 0
        for i in 0..<2_000 {
            if MenuBarHitTester.isPointInMenuBar(CGPoint(x: Double(i % 1500), y: 400), regions: regions) { hits &+= 1 }
        }
        let t0 = threadCpuNanos()
        for i in 0..<fastRejectN {
            let p = CGPoint(x: Double((i * 19) % 3500), y: 120.0 + Double(i & 255))
            if MenuBarHitTester.isPointInMenuBar(p, regions: regions) { hits &+= 1 }
        }
        let t1 = threadCpuNanos()
        let rejectNs = Double(t1 - t0) / Double(fastRejectN)

        // 2. 滚动手势识别器热路径微基准（窗内起滑 + 栏内切换）
        let recognizer = ScrollGestureRecognizer()
        let config = RecognizerConfig()
        let sampleN = 100_000
        var switches = 0
        var ts = 10.0
        for _ in 0..<1_000 {
            ts += 0.30
            let sample = ScrollSample(
                timestamp: ts, scrollingDeltaX: 0, scrollingDeltaY: 12,
                fixedPtDeltaX: 0, fixedPtDeltaY: 0, isContinuous: false,
                isDirectionInvertedFromDevice: false, phaseRaw: 0, momentumPhaseRaw: 0,
                isSyntheticEvent: false, spaceTriggerMatched: true, appSwitchTriggerHeld: false,
                bypassKeyHeld: false, isInMenuBar: true, isAppSwitchSessionActive: false
            )
            if case .switchSpace = recognizer.process(sample, config: config) { switches &+= 1 }
        }
        let t2 = threadCpuNanos()
        for _ in 0..<sampleN {
            ts += 0.30
            let sample = ScrollSample(
                timestamp: ts, scrollingDeltaX: 0, scrollingDeltaY: 12,
                fixedPtDeltaX: 0, fixedPtDeltaY: 0, isContinuous: false,
                isDirectionInvertedFromDevice: false, phaseRaw: 0, momentumPhaseRaw: 0,
                isSyntheticEvent: false, spaceTriggerMatched: true, appSwitchTriggerHeld: false,
                bypassKeyHeld: false, isInMenuBar: true, isAppSwitchSessionActive: false
            )
            if case .switchSpace = recognizer.process(sample, config: config) { switches &+= 1 }
        }
        let t3 = threadCpuNanos()
        let recognizerNs = Double(t3 - t2) / Double(sampleN)

        print(String(
            format: "TopSwitchCore (-O WMO) | menubar fast-reject: %.2f ns/op (hits=%d) | recognizer: %.2f ns/op (switches=%d)",
            rejectNs, hits, recognizerNs, switches
        ))
    }
}
SWIFT

swiftc -O -whole-module-optimization -parse-as-library -package-name TopSwitch \
    "$ROOT_DIR/Sources/TopSwitchCore/Log.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/VirtualKeyCodes.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/Localization.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/Shortcuts.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/Models.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/SpaceSwitcher.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/MenuBarGeometry.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/ScrollFrame.swift" \
    "$ROOT_DIR/Sources/TopSwitchCore/ScrollGestureRecognizer.swift" \
    "$TMP_DIR/BenchMain.swift" \
    -o "$TMP_DIR/topswitch-bench"

"$TMP_DIR/topswitch-bench"
