import AppKit
import ColorSync
import CoreGraphics
import Darwin
import Foundation
import os

/// 桌面切换抽象协议（便于测试替换）
public protocol SpaceSwitching: Sendable {
    /// 请求切换到相邻桌面（忽略返回值）
    func switchSpace(_ direction: SpaceDirection, atPoint: CGPoint?)
    /// 返回是否已发出请求。实际切换完成以系统通知为准。
    func requestSwitch(_ direction: SpaceDirection, atPoint: CGPoint?) -> Bool
}

public extension SpaceSwitching {
    /// 默认桥接至 `switchSpace`
    func requestSwitch(_ direction: SpaceDirection, atPoint point: CGPoint?) -> Bool {
        switchSpace(direction, atPoint: point)
        return true
    }

    /// 在当前光标所在显示器请求切换桌面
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

    /// 判断当前空间在指定方向上是否存在相邻桌面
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
    /// SkyLight 符号热键编号
    public let hotKeyID: Int32
    /// 虚拟键码
    public let keyCode: CGKeyCode
    /// 修饰键标志位
    public let flags: CGEventFlags
    /// 该系统快捷键是否已启用
    public let isEnabled: Bool

    /// 初始化系统符号热键绑定信息
    public init(hotKeyID: Int32, keyCode: CGKeyCode, flags: CGEventFlags, isEnabled: Bool) {
        self.hotKeyID = hotKeyID
        self.keyCode = keyCode
        self.flags = flags
        self.isEnabled = isEnabled
    }

    /// 紧凑符号字符串表示（例如 `"⌃←"`）
    public var displayString: String {
        KeyCombo(keyCode: UInt32(keyCode), modifiers: .from(cgEventFlags: flags)).displayString
    }

    fileprivate var eventFlags: CGEventFlags {
        // macOS 方向键事件带有 Fn 标记，同一组合不能因标记缺失而被误认为两个绑定。
        VirtualKeyCode.arrowKeyRange.contains(keyCode) ? flags.union(.maskSecondaryFn) : flags
    }

    fileprivate func isUsable(for direction: SpaceDirection) -> Bool {
        let expected = direction == .left ? SymbolicHotKeyID.moveLeftASpace : SymbolicHotKeyID.moveRightASpace
        let key = UInt32(keyCode)
        // 损坏或不完整的绑定绝不能把裸字母、方向键或单独的修饰键发往前台应用。
        return hotKeyID == expected && key <= VirtualKeyCode.maxValidKeyCode && !KeyCodeFormatter.isModifierKey(key)
            && (!flags.intersection([.maskControl, .maskAlternate, .maskCommand]).isEmpty
                || KeyCodeFormatter.isFunctionKey(key))
    }
}

/// 与执行路径共用的一次性只读快照。桌面序号从 1 开始，信息不可靠时保持未知。
public struct SpaceDiagnostics: Equatable, Sendable {
    /// 指定方向的桌面切换可用状态
    public enum Availability: Equatable, Sendable {
        /// 可正常切换
        case ready
        /// 当前显示器只有一个桌面
        case singleSpace
        /// 已到达首尾边界
        case atBoundary
        /// 无法获取可靠的空间列表
        case spacesUnavailable
        /// 系统切换快捷键不可用或冲突
        case shortcutUnavailable
        /// 系统切换快捷键已被关闭
        case shortcutDisabled
    }

    /// 当前桌面在列表中的 1-based 位置
    public let position: Int?
    /// 当前显示器的桌面总数
    public let count: Int?
    /// 向左切换桌面系统热键绑定
    public let left: SpaceHotKeyBinding?
    /// 向右切换桌面系统热键绑定
    public let right: SpaceHotKeyBinding?

    /// 从空间 ID 列表与左右热键构造只读诊断快照
    public init(currentSpaceID: Int64?, spaceIDs: [Int64], left: SpaceHotKeyBinding?, right: SpaceHotKeyBinding?) {
        let index = currentSpaceID.flatMap { SpaceBoundaryChecker.currentIndex($0, in: spaceIDs) }
        self.position = index.map { $0 + 1 }
        self.count = index == nil ? nil : spaceIDs.count
        self.left = left
        self.right = right
    }

    /// 评估指定方向是否可以执行切换
    public func availability(_ direction: SpaceDirection) -> Availability {
        guard let position, let count else { return .spacesUnavailable }
        guard count > 1 else { return .singleSpace }
        guard let binding = direction == .left ? left : right else { return .shortcutUnavailable }
        guard binding.isEnabled else { return .shortcutDisabled }
        guard binding.isUsable(for: direction) else { return .shortcutUnavailable }
        if let left, let right, left.isEnabled && right.isEnabled,
            left.keyCode == right.keyCode && left.eventFlags == right.eventFlags
        {
            return .shortcutUnavailable
        }
        if direction == .left ? position == 1 : position == count { return .atBoundary }
        return .ready
    }

    /// 仅当指定方向可安全切换时返回其系统热键绑定
    public func availableBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding? {
        guard availability(direction) == .ready else { return nil }
        return direction == .left ? left : right
    }
}

/// SkyLight 系统热键与显示器空间只读查询抽象协议（便于单元测试注入）
public protocol SkyLightBridging: Sendable {
    /// SkyLight 符号是否加载成功
    var isAvailable: Bool { get }
    /// 是否启用了「显示器具有单独的空间」策略（线程安全缓存值）
    var screensHaveSeparateSpaces: Bool { get }
    /// 读取左右桌面切换热键绑定
    func readHotKeyBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding?
    /// 按符号热键 ID 读取系统热键绑定
    func readHotKeyBinding(id hotKeyID: Int32, enabledOnly: Bool) -> SpaceHotKeyBinding?
    /// 查询指定 Quartz 坐标所在显示器的桌面与热键只读诊断快照
    func diagnostics(atQuartzPoint point: CGPoint?) -> SpaceDiagnostics
    /// 查询指定 Quartz 坐标所属显示器的 `CGDirectDisplayID`
    func displayID(atQuartzPoint point: CGPoint) -> CGDirectDisplayID?
}

/// 只读访问 SkyLight 的系统符号热键与空间列表。
public final class SkyLightHotKeyBridge: SkyLightBridging, @unchecked Sendable {
    /// 进程内共享只读桥接实例
    public static let shared = SkyLightHotKeyBridge()

    /// 向左切换桌面符号热键 ID
    public static let hotKeySpaceLeft: Int32 = SymbolicHotKeyID.moveLeftASpace
    /// 向右切换桌面符号热键 ID
    public static let hotKeySpaceRight: Int32 = SymbolicHotKeyID.moveRightASpace

    // 经本机 arm64 macOS 实测验证的精确 C ABI：outKeyEquivalent (2B), outVirtualKeyCode (2B), outModifiers (4B)
    private typealias CGSGetSymbolicHotKeyValueFunc =
        @convention(c) (
            Int32,
            UnsafeMutablePointer<UInt16>,
            UnsafeMutablePointer<UInt16>,
            UnsafeMutablePointer<UInt32>
        ) -> Int32
    // C Boolean / uint8_t 返回值（非零为启用），避免将非 0/1 字节强转为 Swift Bool 产生未定义行为
    private typealias CGSIsSymbolicHotKeyEnabledFunc = @convention(c) (Int32) -> UInt8
    private typealias SLSMainConnectionIDFunc = @convention(c) () -> Int32
    private typealias SLSCopyManagedDisplaySpacesFunc = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private let getValueFn: CGSGetSymbolicHotKeyValueFunc?
    private let isEnabledFn: CGSIsSymbolicHotKeyEnabledFunc?
    private let mainConnectionFn: SLSMainConnectionIDFunc?
    private let copyManagedDisplaySpacesFn: SLSCopyManagedDisplaySpacesFunc?
    private let separateSpacesLock = OSAllocatedUnfairLock<Bool>(initialState: true)

    private init() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let library = dlopen(path, RTLD_NOW) else {
            let reason = dlerror().map { String(cString: $0) } ?? "unknown error"
            TopSwitchLog.skylight.error("Failed to dlopen SkyLight: \(reason, privacy: .public)")
            self.getValueFn = nil
            self.isEnabledFn = nil
            self.mainConnectionFn = nil
            self.copyManagedDisplaySpacesFn = nil
            return
        }

        func loadSymbol<T>(_ name: String, as type: T.Type) -> T? {
            guard let symbol = dlsym(library, name) else {
                TopSwitchLog.skylight.error("Missing SkyLight symbol: \(name, privacy: .public)")
                return nil
            }
            return unsafeBitCast(symbol, to: type)
        }

        self.getValueFn = loadSymbol("CGSGetSymbolicHotKeyValue", as: CGSGetSymbolicHotKeyValueFunc.self)
        self.isEnabledFn = loadSymbol("CGSIsSymbolicHotKeyEnabled", as: CGSIsSymbolicHotKeyEnabledFunc.self)
        self.mainConnectionFn = loadSymbol("SLSMainConnectionID", as: SLSMainConnectionIDFunc.self)
        self.copyManagedDisplaySpacesFn = loadSymbol(
            "SLSCopyManagedDisplaySpaces", as: SLSCopyManagedDisplaySpacesFunc.self
        )
    }

    /// SkyLight 符号热键接口是否可用
    public var isAvailable: Bool {
        getValueFn != nil && isEnabledFn != nil
    }

    /// 线程安全读取由主线程同步的「显示器具有单独的空间」标志
    public var screensHaveSeparateSpaces: Bool {
        separateSpacesLock.withLock { $0 }
    }

    /// 由主线程更新「显示器具有单独的空间」缓存，避免后台队列跨 Actor 读取 `NSScreen`
    public static func updateScreensHaveSeparateSpaces(_ value: Bool) {
        shared.separateSpacesLock.withLock { $0 = value }
    }

    /// 读取指定桌面切换方向的系统热键绑定
    public func readHotKeyBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding? {
        let hotKeyID = (direction == .left) ? Self.hotKeySpaceLeft : Self.hotKeySpaceRight
        return readHotKeyBinding(id: hotKeyID, enabledOnly: false)
    }

    /// 按符号热键 ID 读取系统热键绑定
    public func readHotKeyBinding(id hotKeyID: Int32, enabledOnly: Bool = false) -> SpaceHotKeyBinding? {
        guard let getValueFn, let isEnabledFn else {
            return nil
        }
        let currentlyEnabled = isEnabledFn(hotKeyID) != 0
        if enabledOnly && !currentlyEnabled {
            return nil
        }

        var keyEquivalent: UInt16 = 0
        var virtualKeyCode: UInt16 = 0
        var modifiers: UInt32 = 0

        let error = getValueFn(hotKeyID, &keyEquivalent, &virtualKeyCode, &modifiers)
        guard error == 0, virtualKeyCode != VirtualKeyCode.invalidKeyCode else {
            return nil
        }

        let enabled = enabledOnly ? true : currentlyEnabled
        let flags = CGEventFlags(rawValue: UInt64(modifiers))
        return SpaceHotKeyBinding(
            hotKeyID: hotKeyID,
            keyCode: CGKeyCode(virtualKeyCode),
            flags: flags,
            isEnabled: enabled
        )
    }

    /// 查询指定 Quartz 坐标所在显示器当前的桌面与热键只读诊断快照
    public func diagnostics(atQuartzPoint point: CGPoint? = nil) -> SpaceDiagnostics {
        let spaces = readDisplaySpaces(atQuartzPoint: point)
        return SpaceDiagnostics(
            currentSpaceID: spaces?.currentSpaceID,
            spaceIDs: spaces?.spaceIDs ?? [],
            left: readHotKeyBinding(for: .left),
            right: readHotKeyBinding(for: .right)
        )
    }

    /// 查询指定 Quartz 坐标所属显示器的 `CGDirectDisplayID`
    public func displayID(atQuartzPoint point: CGPoint) -> CGDirectDisplayID? {
        Self.resolveDisplayID(atQuartzPoint: point)
    }

    private func readDisplaySpaces(atQuartzPoint point: CGPoint?) -> (currentSpaceID: Int64, spaceIDs: [Int64])? {
        guard let mainConnectionFn, let copyManagedDisplaySpacesFn else {
            return nil
        }

        let cid = mainConnectionFn()
        guard let entries = copyManagedDisplaySpacesFn(cid)?.takeRetainedValue() as? [[String: Any]],
            !entries.isEmpty
        else {
            return nil
        }

        guard let point = point ?? CGEvent(source: nil)?.location,
            let targetDisplay = Self.resolveDisplayID(atQuartzPoint: point),
            let targetUUID = Self.displayUUID(targetDisplay)
        else {
            return nil
        }
        return Self.parseDisplaySpaces(
            entries,
            target: targetUUID,
            main: Self.displayUUID(CGMainDisplayID()),
            separateSpaces: screensHaveSeparateSpaces
        )
    }

    /// 多屏模式必须匹配光标归属。共享空间时只接受唯一、可核实为主屏的共享记录。
    package static func parseDisplaySpaces(
        _ entries: [[String: Any]],
        target: UUID,
        main: UUID?,
        separateSpaces: Bool
    ) -> (currentSpaceID: Int64, spaceIDs: [Int64])? {
        let matches = entries.filter { entry in
            guard let identifier = entry["Display Identifier"] as? String else { return false }
            let uuid = identifier == "Main" ? main : UUID(uuidString: identifier)
            if uuid == target { return true }
            return !separateSpaces && entries.count == 1 && uuid != nil && uuid == main
        }
        guard matches.count == 1,
            let entry = matches.first,
            let current = entry["Current Space"] as? [String: Any],
            let currentID = extractSpaceID(from: current),
            let spaces = entry["Spaces"] as? [[String: Any]]
        else {
            return nil
        }

        let ids = spaces.compactMap { extractSpaceID(from: $0) }
        // 丢掉一条无法读取的记录会改变相邻关系，热插拔期间应等待下一份完整快照。
        guard ids.count == spaces.count, SpaceBoundaryChecker.currentIndex(currentID, in: ids) != nil else {
            return nil
        }
        return (currentID, ids)
    }

    private static func extractSpaceID(from dict: [String: Any]) -> Int64? {
        guard let number = (dict["ManagedSpaceID"] ?? dict["id64"]) as? NSNumber,
            CFGetTypeID(number) != CFBooleanGetTypeID()
        else {
            return nil
        }
        return number as? Int64
    }

    private static func displayUUID(_ displayID: CGDirectDisplayID) -> UUID? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return UUID(uuidString: CFUUIDCreateString(nil, uuid) as String)
    }

    private static func resolveDisplayID(atQuartzPoint point: CGPoint) -> CGDirectDisplayID? {
        var displayID: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard point.x.isFinite, point.y.isFinite,
            CGGetDisplaysWithPoint(point, 1, &displayID, &count) == .success, count > 0
        else {
            return nil
        }
        return displayID
    }
}

/// 原生桌面切换只使用已启用的系统绑定，查询失败、热键禁用或当前位于边缘时不发键。
public final class SystemSpaceSwitcher: SpaceSwitching, Sendable {
    private let bridge: any SkyLightBridging
    private let cursorLocation: @Sendable () -> CGPoint?
    private let postEvent: @Sendable (CGEvent) -> Void

    /// 初始化原生桌面切换器
    public convenience init(bridge: any SkyLightBridging = SkyLightHotKeyBridge.shared) {
        self.init(
            bridge: bridge,
            cursorLocation: { CGEvent(source: nil)?.location },
            postEvent: { $0.post(tap: .cghidEventTap) }
        )
    }

    /// 供单元测试注入事件提交与光标查询，避免向系统投递键盘事件
    package init(
        bridge: any SkyLightBridging,
        cursorLocation: @escaping @Sendable () -> CGPoint?,
        postEvent: @escaping @Sendable (CGEvent) -> Void
    ) {
        self.bridge = bridge
        self.cursorLocation = cursorLocation
        self.postEvent = postEvent
    }

    /// 尝试切换到相邻桌面（忽略返回值）
    public func switchSpace(_ direction: SpaceDirection, atPoint point: CGPoint?) {
        _ = requestSwitch(direction, atPoint: point)
    }

    /// 校验边界与已启用系统热键后投递完整按键序列
    public func requestSwitch(_ direction: SpaceDirection, atPoint point: CGPoint?) -> Bool {
        guard let point = point ?? cursorLocation(),
            let binding = resolveBinding(for: direction, atPoint: point),
            let events = Self.hotKeyEvents(for: binding)
        else {
            return false
        }
        // 系统热键跟随实时光标。排队期间若指针移到了另一块独立屏幕，就丢弃原屏的请求。
        if bridge.screensHaveSeparateSpaces {
            guard let cursor = cursorLocation(),
                let requested = bridge.displayID(atQuartzPoint: point),
                requested == bridge.displayID(atQuartzPoint: cursor)
            else {
                return false
            }
        }
        for event in events { postEvent(event) }
        return true
    }

    private func resolveBinding(for direction: SpaceDirection, atPoint point: CGPoint?) -> SpaceHotKeyBinding? {
        bridge.diagnostics(atQuartzPoint: point).availableBinding(for: direction)
    }

    /// 所有按下与释放事件成对构造完毕后才能发送，避免创建中途失败遗留修饰键。
    package static func hotKeyEvents(for binding: SpaceHotKeyBinding) -> [CGEvent]? {
        let keyCode = binding.keyCode
        let targetFlags = binding.eventFlags
        guard let source = CGEventSource(stateID: .privateState) else {
            TopSwitchLog.switcher.error("Failed to create private CGEventSource for space switch")
            return nil
        }
        var events: [CGEvent] = []
        func append(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) -> Bool {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else {
                return false
            }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: TopSwitchConstants.syntheticEventUserData)
            events.append(event)
            return true
        }

        let modifierSpecs: [(CGKeyCode, CGEventFlags)] = [
            (CGKeyCode(VirtualKeyCode.leftControl), .maskControl),
            (CGKeyCode(VirtualKeyCode.leftOption), .maskAlternate),
            (CGKeyCode(VirtualKeyCode.leftShift), .maskShift),
            (CGKeyCode(VirtualKeyCode.leftCommand), .maskCommand)
        ]
        let activeModifiers = modifierSpecs.filter { targetFlags.contains($0.1) }

        var runningFlags = CGEventFlags()
        for (modKey, modMask) in activeModifiers {
            runningFlags.insert(modMask)
            guard append(modKey, down: true, flags: runningFlags) else { return nil }
        }

        guard append(keyCode, down: true, flags: targetFlags),
            append(keyCode, down: false, flags: targetFlags)
        else {
            return nil
        }
        for (modKey, modMask) in activeModifiers.reversed() {
            runningFlags.remove(modMask)
            guard append(modKey, down: false, flags: runningFlags) else { return nil }
        }
        return events
    }
}
