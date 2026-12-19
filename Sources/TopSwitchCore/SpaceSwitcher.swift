import AppKit
import ColorSync
import CoreGraphics
import Darwin
import Foundation

/// 桌面切换抽象协议（便于测试替换）
public protocol SpaceSwitching: Sendable {
    func switchSpace(_ direction: SpaceDirection, atPoint: CGPoint?)
    /// 返回是否已发出请求。实际切换完成以系统通知为准。
    func requestSwitch(_ direction: SpaceDirection, atPoint: CGPoint?) -> Bool
}

public extension SpaceSwitching {
    func requestSwitch(_ direction: SpaceDirection, atPoint point: CGPoint?) -> Bool {
        switchSpace(direction, atPoint: point)
        return true
    }

    func switchSpace(_ direction: SpaceDirection) {
        switchSpace(direction, atPoint: nil)
    }
}

/// 纯逻辑空间边界判断器（供单元测试与 SkyLight 边界守卫共用）
public enum SpaceBoundaryChecker {
    fileprivate static func currentIndex(_ current: Int64, in ids: [Int64]) -> Int? {
        guard !ids.isEmpty, Set(ids).count == ids.count else { return nil }
        return ids.firstIndex(of: current)
    }

    public static func canMove(
        _ direction: SpaceDirection,
        currentSpaceID: Int64,
        spaceIDs: [Int64]
    ) -> Bool {
        guard spaceIDs.count > 1, let currentIndex = currentIndex(currentSpaceID, in: spaceIDs) else {
            return false
        }
        switch direction {
        case .left:
            return currentIndex > 0
        case .right:
            return currentIndex < spaceIDs.count - 1
        }
    }
}

/// 系统符号热键绑定信息
public struct SpaceHotKeyBinding: Equatable, Sendable {
    public let hotKeyID: Int32
    public let keyCode: CGKeyCode
    public let flags: CGEventFlags
    public let isEnabled: Bool

    public init(hotKeyID: Int32, keyCode: CGKeyCode, flags: CGEventFlags, isEnabled: Bool) {
        self.hotKeyID = hotKeyID
        self.keyCode = keyCode
        self.flags = flags
        self.isEnabled = isEnabled
    }

    public var displayString: String {
        KeyCombo(keyCode: UInt32(keyCode), modifiers: .from(cgEventFlags: flags)).displayString
    }

    fileprivate var eventFlags: CGEventFlags {
        // macOS 方向键事件带有 Fn 标记，同一组合不能因标记缺失而被误认为两个绑定。
        (0x7B...0x7E).contains(keyCode) ? flags.union(.maskSecondaryFn) : flags
    }

    fileprivate func isUsable(for direction: SpaceDirection) -> Bool {
        let expected = direction == .left ? SkyLightHotKeyBridge.hotKeySpaceLeft : SkyLightHotKeyBridge.hotKeySpaceRight
        let key = UInt32(keyCode)
        // 损坏或不完整的绑定绝不能把裸字母、方向键或单独的修饰键发往前台应用。
        return hotKeyID == expected && key <= 127 && !KeyCodeFormatter.isModifierKey(key)
            && (!flags.intersection([.maskControl, .maskAlternate, .maskCommand]).isEmpty
                || KeyCodeFormatter.isFunctionKey(key))
    }
}

/// 与执行路径共用的一次性只读快照。桌面序号从 1 开始，信息不可靠时保持未知。
public struct SpaceDiagnostics: Equatable, Sendable {
    public enum Availability: Equatable, Sendable {
        case ready, singleSpace, atBoundary, spacesUnavailable, shortcutUnavailable, shortcutDisabled
    }

    public let position: Int?
    public let count: Int?
    public let left: SpaceHotKeyBinding?
    public let right: SpaceHotKeyBinding?

    public init(currentSpaceID: Int64?, spaceIDs: [Int64], left: SpaceHotKeyBinding?, right: SpaceHotKeyBinding?) {
        let index = currentSpaceID.flatMap { SpaceBoundaryChecker.currentIndex($0, in: spaceIDs) }
        self.position = index.map { $0 + 1 }
        self.count = index == nil ? nil : spaceIDs.count
        self.left = left
        self.right = right
    }

    public func availability(_ direction: SpaceDirection) -> Availability {
        guard let position, let count else { return .spacesUnavailable }
        guard count > 1 else { return .singleSpace }
        guard let binding = direction == .left ? left : right else { return .shortcutUnavailable }
        guard binding.isEnabled else { return .shortcutDisabled }
        guard binding.isUsable(for: direction) else { return .shortcutUnavailable }
        if let left, let right, left.isEnabled && right.isEnabled,
           left.keyCode == right.keyCode && left.eventFlags == right.eventFlags { return .shortcutUnavailable }
        if direction == .left ? position == 1 : position == count { return .atBoundary }
        return .ready
    }

    public func availableBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding? {
        guard availability(direction) == .ready else { return nil }
        return direction == .left ? left : right
    }
}

/// 只读访问 SkyLight 的系统符号热键与空间列表。
public final class SkyLightHotKeyBridge: @unchecked Sendable {
    public static let shared = SkyLightHotKeyBridge()

    public static let hotKeySpaceLeft: Int32 = 79
    public static let hotKeySpaceRight: Int32 = 81

    // 经本机 arm64 macOS 实测验证的精确 C ABI：outKeyEquivalent (2B), outVirtualKeyCode (2B), outModifiers (4B)
    private typealias CGSGetSymbolicHotKeyValueFunc = @convention(c) (
        Int32,
        UnsafeMutablePointer<UInt16>,
        UnsafeMutablePointer<UInt16>,
        UnsafeMutablePointer<UInt32>
    ) -> Int32
    private typealias CGSIsSymbolicHotKeyEnabledFunc = @convention(c) (Int32) -> Bool
    private typealias SLSMainConnectionIDFunc = @convention(c) () -> Int32
    private typealias SLSCopyManagedDisplaySpacesFunc = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private let handle: UnsafeMutableRawPointer?
    private let getValueFn: CGSGetSymbolicHotKeyValueFunc?
    private let isEnabledFn: CGSIsSymbolicHotKeyEnabledFunc?
    private let mainConnectionFn: SLSMainConnectionIDFunc?
    private let copyManagedDisplaySpacesFn: SLSCopyManagedDisplaySpacesFunc?

    private init() {
        let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
        self.handle = h
        if let h = h {
            self.getValueFn = dlsym(h, "CGSGetSymbolicHotKeyValue").map {
                unsafeBitCast($0, to: CGSGetSymbolicHotKeyValueFunc.self)
            }
            self.isEnabledFn = dlsym(h, "CGSIsSymbolicHotKeyEnabled").map {
                unsafeBitCast($0, to: CGSIsSymbolicHotKeyEnabledFunc.self)
            }
            self.mainConnectionFn = dlsym(h, "SLSMainConnectionID").map {
                unsafeBitCast($0, to: SLSMainConnectionIDFunc.self)
            }
            self.copyManagedDisplaySpacesFn = dlsym(h, "SLSCopyManagedDisplaySpaces").map {
                unsafeBitCast($0, to: SLSCopyManagedDisplaySpacesFunc.self)
            }
        } else {
            self.getValueFn = nil
            self.isEnabledFn = nil
            self.mainConnectionFn = nil
            self.copyManagedDisplaySpacesFn = nil
        }
    }

    public var isAvailable: Bool {
        getValueFn != nil && isEnabledFn != nil
    }

    public func readHotKeyBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding? {
        let hotKeyID = (direction == .left) ? Self.hotKeySpaceLeft : Self.hotKeySpaceRight
        return readHotKeyBinding(id: hotKeyID, enabledOnly: false)
    }

    func readHotKeyBinding(id hotKeyID: Int32, enabledOnly: Bool = false) -> SpaceHotKeyBinding? {
        guard let getValueFn = getValueFn, let isEnabledFn = isEnabledFn else {
            return nil
        }
        if enabledOnly && !isEnabledFn(hotKeyID) {
            return nil
        }

        var keyEquivalent: UInt16 = 0
        var virtualKeyCode: UInt16 = 0
        var modifiers: UInt32 = 0

        let error = getValueFn(hotKeyID, &keyEquivalent, &virtualKeyCode, &modifiers)
        guard error == 0, virtualKeyCode != 0xFFFF else {
            return nil
        }

        let enabled = enabledOnly ? true : isEnabledFn(hotKeyID)
        let flags = CGEventFlags(rawValue: UInt64(modifiers))
        return SpaceHotKeyBinding(
            hotKeyID: hotKeyID,
            keyCode: CGKeyCode(virtualKeyCode),
            flags: flags,
            isEnabled: enabled
        )
    }

    public func diagnostics(atQuartzPoint point: CGPoint? = nil) -> SpaceDiagnostics {
        let spaces = readDisplaySpaces(atQuartzPoint: point)
        return SpaceDiagnostics(
            currentSpaceID: spaces?.currentSpaceID, spaceIDs: spaces?.spaceIDs ?? [],
            left: readHotKeyBinding(for: .left), right: readHotKeyBinding(for: .right)
        )
    }

    /// 查询指定 Quartz 坐标所在显示器当前的 (currentSpaceID, spaceIDs)
    public func readDisplaySpaces(atQuartzPoint point: CGPoint?) -> (currentSpaceID: Int64, spaceIDs: [Int64])? {
        guard let mainConnectionFn = mainConnectionFn,
              let copyManagedDisplaySpacesFn = copyManagedDisplaySpacesFn else {
            return nil
        }

        let cid = mainConnectionFn()
        guard let entries = copyManagedDisplaySpacesFn(cid)?.takeRetainedValue() as? [[String: Any]],
              !entries.isEmpty else {
            return nil
        }

        guard let point = point ?? CGEvent(source: nil)?.location,
              let targetDisplay = Self.displayID(atQuartzPoint: point),
              let targetUUID = Self.displayUUID(targetDisplay) else { return nil }
        return Self.parseDisplaySpaces(
            entries, target: targetUUID, main: Self.displayUUID(CGMainDisplayID()),
            separateSpaces: NSScreen.screensHaveSeparateSpaces
        )
    }

    /// 多屏模式必须匹配光标归属。共享空间时只接受唯一、可核实为主屏的共享记录。
    package static func parseDisplaySpaces(
        _ entries: [[String: Any]], target: UUID, main: UUID?, separateSpaces: Bool
    ) -> (currentSpaceID: Int64, spaceIDs: [Int64])? {
        let matches = entries.filter { entry in
            guard let identifier = entry["Display Identifier"] as? String else { return false }
            let uuid = identifier == "Main" ? main : UUID(uuidString: identifier)
            if uuid == target { return true }
            return !separateSpaces && entries.count == 1 && uuid != nil && uuid == main
        }
        guard matches.count == 1, let entry = matches.first,
              let current = entry["Current Space"] as? [String: Any],
              let currentID = extractSpaceID(from: current),
              let spaces = entry["Spaces"] as? [[String: Any]] else { return nil }

        let ids = spaces.compactMap { extractSpaceID(from: $0) }
        // 丢掉一条无法读取的记录会改变相邻关系，热插拔期间应等待下一份完整快照。
        guard ids.count == spaces.count, SpaceBoundaryChecker.currentIndex(currentID, in: ids) != nil else { return nil }
        return (currentID, ids)
    }

    private static func extractSpaceID(from dict: [String: Any]) -> Int64? {
        guard let number = (dict["ManagedSpaceID"] ?? dict["id64"]) as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number as? Int64
    }

    private static func displayUUID(_ displayID: CGDirectDisplayID) -> UUID? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return UUID(uuidString: CFUUIDCreateString(nil, uuid) as String)
    }

    fileprivate static func displayID(atQuartzPoint point: CGPoint) -> CGDirectDisplayID? {
        var displayID: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard point.x.isFinite, point.y.isFinite,
              CGGetDisplaysWithPoint(point, 1, &displayID, &count) == .success, count > 0 else { return nil }
        return displayID
    }
}

/// 原生桌面切换只使用已启用的系统绑定，查询失败、热键禁用或当前位于边缘时不发键。
public final class SystemSpaceSwitcher: SpaceSwitching, Sendable {
    private enum VirtualKey {
        static let command: CGKeyCode = 0x37
        static let shift: CGKeyCode = 0x38
        static let option: CGKeyCode = 0x3A
        static let control: CGKeyCode = 0x3B
    }

    private let bridge: SkyLightHotKeyBridge

    public init(bridge: SkyLightHotKeyBridge = .shared) {
        self.bridge = bridge
    }

    public func resolveBinding(for direction: SpaceDirection, atPoint point: CGPoint? = nil) -> SpaceHotKeyBinding? {
        bridge.diagnostics(atQuartzPoint: point).availableBinding(for: direction)
    }

    public func switchSpace(_ direction: SpaceDirection, atPoint point: CGPoint?) {
        _ = requestSwitch(direction, atPoint: point)
    }

    public func requestSwitch(_ direction: SpaceDirection, atPoint point: CGPoint?) -> Bool {
        guard let point = point ?? CGEvent(source: nil)?.location,
              let binding = resolveBinding(for: direction, atPoint: point),
              let events = Self.hotKeyEvents(for: binding) else { return false }
        // 系统热键跟随实时光标。排队期间若指针移到了另一块独立屏幕，就丢弃原屏的请求。
        if NSScreen.screensHaveSeparateSpaces {
            guard let cursor = CGEvent(source: nil)?.location,
                  let requested = SkyLightHotKeyBridge.displayID(atQuartzPoint: point),
                  requested == SkyLightHotKeyBridge.displayID(atQuartzPoint: cursor) else { return false }
        }
        for event in events { event.post(tap: .cghidEventTap) }
        return true
    }

    /// 所有按下与释放事件成对构造完毕后才能发送，避免创建中途失败遗留修饰键。
    package static func hotKeyEvents(for binding: SpaceHotKeyBinding) -> [CGEvent]? {
        let keyCode = binding.keyCode
        let targetFlags = binding.eventFlags
        guard let source = CGEventSource(stateID: .privateState) else { return nil }
        var events: [CGEvent] = []
        func append(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) -> Bool {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return false }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: NativeAppSwitcher.syntheticEventUserData)
            events.append(event)
            return true
        }

        let modifierSpecs: [(CGKeyCode, CGEventFlags)] = [
            (VirtualKey.control, .maskControl),
            (VirtualKey.option, .maskAlternate),
            (VirtualKey.shift, .maskShift),
            (VirtualKey.command, .maskCommand)
        ]
        let activeModifiers = modifierSpecs.filter { targetFlags.contains($0.1) }

        var runningFlags = CGEventFlags()
        for (modKey, modMask) in activeModifiers {
            runningFlags.insert(modMask)
            guard append(modKey, down: true, flags: runningFlags) else { return nil }
        }

        guard append(keyCode, down: true, flags: targetFlags),
              append(keyCode, down: false, flags: targetFlags) else { return nil }
        for (modKey, modMask) in activeModifiers.reversed() {
            runningFlags.remove(modMask)
            guard append(modKey, down: false, flags: runningFlags) else { return nil }
        }
        return events
    }
}
