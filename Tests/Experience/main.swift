import AppKit
import TopSwitchCore

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.prohibited)
    var results = [String: (String, Bool)]()
    func check(_ name: String, _ passed: Bool) {
        let id = String(name.prefix(3))
        precondition(results[id] == nil, "重复编号 \(id)")
        results[id] = (name, passed)
    }
    runGestureScenarios(check)
    runExtraGestureScenarios(check)
    runConfigScenarios(check)
    runExtraConfigScenarios(check)
    runDisplayScenarios(check)
    EventTapService.runEventScenarios(check)
    runStatusScenarios(check)
    runSpaceSafetyScenarios(check)
    runPreviewScenarios(check)
    runSessionScenarios(check)
    runNativeSwitcherScenarios(check)
    runExclusionScenarios(check)
    runAccessibilityScenarios(check)
    runAppearanceScenarios(check)
    AppDelegate().verifyContextMenu(check)
    AppDelegate().verifyRecovery(check)
    runLifecycleScenarios(check)
    for key in results.keys.sorted() {
        let (name, passed) = results[key]!
        print(passed ? "PASS" : "DIFF", name)
    }
    let failed = results.values.filter { !$0.1 }.count
    print("体验断言共 \(results.count) 项，符合 \(results.count - failed) 项，偏差 \(failed) 项")
    if let path = ProcessInfo.processInfo.environment["TOPSWITCH_QA_SCREENSHOTS"] {
        do {
            try renderInterfaceScenarios(at: URL(fileURLWithPath: path, isDirectory: true))
        } catch {
            print("DIFF 离屏界面检查失败", error.localizedDescription)
            exit(1)
        }
    }
    if failed > 0 { exit(1) }
}
