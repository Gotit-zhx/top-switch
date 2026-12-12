import CoreGraphics
import Foundation
import TopSwitchCore

/// 只读系统状态，合成事件仅在内存中验证。全程不调用 switchSpace 或 requestSwitch。
@MainActor
func runSpaceSafetyScenarios(_ check: (String, Bool) -> Void) {
    let left = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: [.maskControl, .maskSecondaryFn], isEnabled: true)
    let right = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 124, flags: [.maskControl, .maskSecondaryFn], isEnabled: true)
    let disabled = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: false)
    func snapshot(_ current: Int64? = 11, ids: [Int64] = [56, 11, 32],
                  lhs: SpaceHotKeyBinding? = left, rhs: SpaceHotKeyBinding? = right) -> SpaceDiagnostics {
        SpaceDiagnostics(currentSpaceID: current, spaceIDs: ids, left: lhs, right: rhs)
    }
    let both = [SpaceDirection.left, .right]
    check("B01 当前空间按系统排列计数，热键正确显示", snapshot().position == 2 && snapshot().count == 3 &&
          left.displayString == "⌃←" && right.displayString == "⌃→" &&
          snapshot().availableBinding(for: .left) == left && snapshot().availableBinding(for: .right) == right)
    let single = snapshot(ids: [11])
    check("B02 单桌面给出独立原因，两个方向都不发送", single.position == 1 && single.count == 1 &&
          both.allSatisfy { single.availability($0) == .singleSpace && single.availableBinding(for: $0) == nil })
    let unknown = [snapshot(nil), snapshot(ids: []), snapshot(22), snapshot(ids: [11, 77, 77])]
    check("B03 空间信息未知或重复时不虚构序号、不发键", unknown.allSatisfy { state in
        state.position == nil && state.count == nil &&
            both.allSatisfy { state.availability($0) == .spacesUnavailable && state.availableBinding(for: $0) == nil }
    })
    check("B04 到达边界时只允许反方向，单次输入不环绕", both.allSatisfy { direction in
        let edge = snapshot(direction == .left ? 56 : 32)
        return edge.availability(direction) == .atBoundary && edge.availableBinding(for: direction) == nil &&
               edge.availability(direction.flipped) == .ready && edge.availableBinding(for: direction.flipped) != nil
    })
    let off = snapshot(lhs: disabled)
    check("B05 系统禁用向左切换时不尝试开启，向右仍可用", off.availability(.left) == .shortcutDisabled &&
          off.availableBinding(for: .left) == nil && off.availableBinding(for: .right) == right)
    let missing = snapshot(rhs: nil)
    check("B06 未读到热键时不猜测默认组合", missing.availability(.right) == .shortcutUnavailable &&
          missing.availableBinding(for: .right) == nil && missing.availableBinding(for: .left) == left)
    let custom = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 35, flags: [.maskAlternate, .maskControl], isEnabled: true)
    let function = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 120, flags: [], isEnabled: true)
    let assigned = snapshot(lhs: custom, rhs: function)
    check("B07 保留已启用的自定义组合与独立功能键", assigned.availableBinding(for: .left) == custom &&
          assigned.availableBinding(for: .right) == function && custom.displayString == "⌃⌥P" && function.displayString == "F2")
    let invalid = [
        SpaceHotKeyBinding(hotKeyID: 79, keyCode: 0, flags: [], isEnabled: true),
        SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskSecondaryFn, isEnabled: true),
        SpaceHotKeyBinding(hotKeyID: 79, keyCode: 55, flags: .maskControl, isEnabled: true),
        SpaceHotKeyBinding(hotKeyID: 79, keyCode: 0xffff, flags: .maskControl, isEnabled: true),
        right
    ]
    check("B08 拒绝损坏的键码、裸按键、方向错配和单独修饰键", invalid.allSatisfy {
        snapshot(lhs: $0).availableBinding(for: .left) == nil
    })
    let sameBinding = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 123, flags: .maskControl, isEnabled: true)
    check("B09 两方向系统热键相同不能确定目标", both.allSatisfy {
        snapshot(rhs: sameBinding).availability($0) == .shortcutUnavailable
    })

    typealias Entry = [String: Any]
    let main = UUID(), other = UUID()
    func display(_ identifier: String, current: Int, spaces: [Entry]) -> Entry {
        ["Display Identifier": identifier, "Current Space": ["ManagedSpaceID": current], "Spaces": spaces]
    }
    let first = display(main.uuidString, current: 7, spaces: [["ManagedSpaceID": 7]])
    let second = display(other.uuidString.lowercased(), current: 9, spaces: [["id64": 5], ["id64": 9]])
    func read(_ entries: [Entry], separate: Bool = true) -> (currentSpaceID: Int64, spaceIDs: [Int64])? {
        SkyLightHotKeyBridge.parseDisplaySpaces(entries, target: other, main: main, separateSpaces: separate)
    }
    let actual = read([first, second])
    check("B10 多屏按 UUID 匹配对应桌面，支持 id64", actual?.currentSpaceID == 9 && actual?.spaceIDs == [5, 9])
    check("B11 拔屏后 UUID 缺失或重复时不回退到第一屏",
          read([]) == nil && read([first]) == nil && read([first, second, second]) == nil)
    let shared = display("Main", current: 5, spaces: [["id64": 5], ["id64": 9]])
    check("B12 共享空间只采用唯一主屏记录", read([shared], separate: false)?.currentSpaceID == 5 &&
          read([first], separate: false)?.currentSpaceID == 7 && read([shared]) == nil &&
          read([shared, first], separate: false) == nil)
    let malformed = [[["id64": 9], [:]], [["id64": 9], ["id64": true]], [["id64": 9], ["id64": 1.5]],
                     [["id64": 9], ["id64": 9]], [["id64": 5]]] as [[Entry]]
    check("B13 空间记录残缺时不改变相邻关系", malformed.allSatisfy {
        read([display(other.uuidString, current: 9, spaces: $0)]) == nil
    })
    let events = SystemSpaceSwitcher.hotKeyEvents(for: custom) ?? []
    check("B14 自定义热键按下与释放事件成对构造并标记来源", events.count == 6 &&
          events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [59, 58, 35, 35, 58, 59] &&
          events[2].type == .keyDown && events[3].type == .keyUp && events[2].flags == custom.flags &&
          events.last?.flags == [] && events.allSatisfy {
              $0.getIntegerValueField(.eventSourceUserData) == NativeAppSwitcher.syntheticEventUserData
          })
    let outside = SkyLightHotKeyBridge.shared.diagnostics(atQuartzPoint: CGPoint(x: -50_000_000, y: -50_000_000))
    check("B15 屏幕外坐标不回退到主屏", both.allSatisfy { outside.availability($0) == .spacesUnavailable })
    let regions = MenuBarHitTester.currentScreenRegions()
    check("B16 本机每块屏幕只读诊断，当前空间序号与总数自洽", !regions.isEmpty && regions.allSatisfy {
        let r = $0.menuBarQuartzRect
        let state = SkyLightHotKeyBridge.shared.diagnostics(atQuartzPoint: CGPoint(x: r.midX, y: r.minY))
        guard let count = state.count, let position = state.position else { return false }
        return count > 0 && position > 0 && position <= count
    })
}
