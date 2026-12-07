import ColorSync
import CoreGraphics
import Darwin
import Foundation

/// 桌面切换抽象协议（便于测试替换）
public protocol SpaceSwitching: Sendable {
    func switchSpace(_ direction: SpaceDirection, atPoint: CGPoint?)
}

public extension SpaceSwitching {
    func switchSpace(_ direction: SpaceDirection) {
        switchSpace(direction, atPoint: nil)
    }
}

/// 纯逻辑空间边界判断器（供单元测试与 SkyLight 边界守卫共用）
public enum SpaceBoundaryChecker {
    public static func canMove(
        _ direction: SpaceDirection,
        currentSpaceID: Int64,
        spaceIDs: [Int64]
    ) -> Bool {
        guard spaceIDs.count > 1, let currentIndex = spaceIDs.firstIndex(of: currentSpaceID) else {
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
}

/// 通过 dlopen/dlsym 动态桥接 SkyLight 符号热键与空间列表 API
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
    private typealias CGSSetSymbolicHotKeyEnabledFunc = @convention(c) (Int32, Bool) -> Int32
    private typealias SLSMainConnectionIDFunc = @convention(c) () -> Int32
    private typealias SLSCopyManagedDisplaySpacesFunc = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private let handle: UnsafeMutableRawPointer?
    private let getValueFn: CGSGetSymbolicHotKeyValueFunc?
    private let isEnabledFn: CGSIsSymbolicHotKeyEnabledFunc?
    private let setEnabledFn: CGSSetSymbolicHotKeyEnabledFunc?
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
            self.setEnabledFn = dlsym(h, "CGSSetSymbolicHotKeyEnabled").map {
                unsafeBitCast($0, to: CGSSetSymbolicHotKeyEnabledFunc.self)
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
            self.setEnabledFn = nil
            self.mainConnectionFn = nil
            self.copyManagedDisplaySpacesFn = nil
        }
    }

    public var isAvailable: Bool {
        getValueFn != nil && isEnabledFn != nil
    }

    public func readHotKeyBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding? {
        let hotKeyID = (direction == .left) ? Self.hotKeySpaceLeft : Self.hotKeySpaceRight
        guard let getValueFn = getValueFn, let isEnabledFn = isEnabledFn else {
            return nil
        }

        var keyEquivalent: UInt16 = 0
        var virtualKeyCode: UInt16 = 0
        var modifiers: UInt32 = 0

        let error = getValueFn(hotKeyID, &keyEquivalent, &virtualKeyCode, &modifiers)
        guard error == 0, virtualKeyCode != 0xFFFF else {
            return nil
        }

        let enabled = isEnabledFn(hotKeyID)
        let flags = CGEventFlags(rawValue: UInt64(modifiers))
        return SpaceHotKeyBinding(
            hotKeyID: hotKeyID,
            keyCode: CGKeyCode(virtualKeyCode),
            flags: flags,
            isEnabled: enabled
        )
    }

    @discardableResult
    public func setHotKeyEnabled(_ hotKeyID: Int32, enabled: Bool) -> Bool {
        guard let setEnabledFn = setEnabledFn else {
            return false
        }
        return setEnabledFn(hotKeyID, enabled) == 0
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

        let targetUUID = point.flatMap { displayUUID(atQuartzPoint: $0) }
        let matchedEntry: [String: Any]
        if let targetUUID = targetUUID,
           let exact = entries.first(where: { ($0["Display Identifier"] as? String) == targetUUID }) {
            matchedEntry = exact
        } else {
            matchedEntry = entries[0]
        }

        guard let currentDict = matchedEntry["Current Space"] as? [String: Any],
              let currentID = extractSpaceID(from: currentDict),
              let spacesArray = matchedEntry["Spaces"] as? [[String: Any]] else {
            return nil
        }

        let spaceIDs = spacesArray.compactMap { extractSpaceID(from: $0) }
        guard !spaceIDs.isEmpty else { return nil }
        return (currentID, spaceIDs)
    }

    private func extractSpaceID(from dict: [String: Any]) -> Int64? {
        if let num = dict["ManagedSpaceID"] as? NSNumber {
            return num.int64Value
        }
        if let num = dict["id64"] as? NSNumber {
            return num.int64Value
        }
        return nil
    }

    private func displayUUID(atQuartzPoint point: CGPoint) -> String? {
        var displayID: CGDirectDisplayID = 0
        var count: UInt32 = 0
        let err = CGGetDisplaysWithPoint(point, 1, &displayID, &count)
        guard err == .success, count > 0,
              let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else {
            return nil
        }
        return CFUUIDCreateString(nil, uuid) as String?
    }
}

/// 原生 macOS 桌面切换实现：内置空间边界守卫，尊重系统符号热键配置，必要时临时启用后还原
public final class SystemSpaceSwitcher: SpaceSwitching, @unchecked Sendable {
    private enum VirtualKey {
        static let leftArrow: CGKeyCode = 0x7B
        static let rightArrow: CGKeyCode = 0x7C
        static let downArrow: CGKeyCode = 0x7D
        static let upArrow: CGKeyCode = 0x7E
        static let command: CGKeyCode = 0x37
        static let shift: CGKeyCode = 0x38
        static let option: CGKeyCode = 0x3A
        static let control: CGKeyCode = 0x3B
    }

    private let bridge: SkyLightHotKeyBridge
    private let restoreLock = NSLock()
    private var pendingRestoreTokens: [Int32: UInt64] = [:]
    private let restoreQueue = DispatchQueue(label: "com.topswitch.hotkey-restore", qos: .utility)

    public init(bridge: SkyLightHotKeyBridge = .shared) {
        self.bridge = bridge
    }

    public func resolveBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding {
        if let binding = bridge.readHotKeyBinding(for: direction) {
            return binding
        }
        let defaultID = (direction == .left) ? SkyLightHotKeyBridge.hotKeySpaceLeft : SkyLightHotKeyBridge.hotKeySpaceRight
        let defaultKey = (direction == .left) ? VirtualKey.leftArrow : VirtualKey.rightArrow
        return SpaceHotKeyBinding(
            hotKeyID: defaultID,
            keyCode: defaultKey,
            flags: [.maskControl, .maskSecondaryFn],
            isEnabled: true
        )
    }

    public func switchSpace(_ direction: SpaceDirection, atPoint point: CGPoint?) {
        // 空间边界硬守卫：若已在最左侧或最右侧桌面，不发送多余热键
        if let displaySpaces = bridge.readDisplaySpaces(atQuartzPoint: point),
           !SpaceBoundaryChecker.canMove(direction, currentSpaceID: displaySpaces.currentSpaceID, spaceIDs: displaySpaces.spaceIDs) {
            return
        }

        let binding = resolveBinding(for: direction)
        let needsTemporaryEnable = !binding.isEnabled

        var restoreToken: UInt64 = 0
        if needsTemporaryEnable {
            _ = bridge.setHotKeyEnabled(binding.hotKeyID, enabled: true)
            restoreLock.lock()
            let nextToken = (pendingRestoreTokens[binding.hotKeyID] ?? 0) &+ 1
            pendingRestoreTokens[binding.hotKeyID] = nextToken
            restoreToken = nextToken
            restoreLock.unlock()
        }

        postHotKeyEvent(keyCode: binding.keyCode, flags: binding.flags)

        if needsTemporaryEnable {
            let hotKeyID = binding.hotKeyID
            let tokenToMatch = restoreToken
            restoreQueue.asyncAfter(deadline: .now() + .milliseconds(80)) { [weak self] in
                guard let self = self else { return }
                self.restoreLock.lock()
                let isLatest = self.pendingRestoreTokens[hotKeyID] == tokenToMatch
                if isLatest {
                    self.pendingRestoreTokens.removeValue(forKey: hotKeyID)
                }
                self.restoreLock.unlock()

                if isLatest {
                    _ = self.bridge.setHotKeyEnabled(hotKeyID, enabled: false)
                }
            }
        }
    }

    private func postHotKeyEvent(keyCode: CGKeyCode, flags: CGEventFlags) {
        // 使用独立 privateState 事件源，避免物理键盘正在按下的修饰键污染合成热键
        guard let source = CGEventSource(stateID: .privateState) else {
            return
        }

        var targetFlags = flags
        if keyCode >= VirtualKey.leftArrow && keyCode <= VirtualKey.upArrow {
            targetFlags.insert(.maskSecondaryFn)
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
            if let modDown = CGEvent(keyboardEventSource: source, virtualKey: modKey, keyDown: true) {
                modDown.flags = runningFlags
                modDown.setIntegerValueField(.eventSourceUserData, value: NativeAppSwitcher.syntheticEventUserData)
                modDown.post(tap: .cghidEventTap)
            }
        }

        if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true) {
            keyDown.flags = targetFlags
            keyDown.setIntegerValueField(.eventSourceUserData, value: NativeAppSwitcher.syntheticEventUserData)
            keyDown.post(tap: .cghidEventTap)
        }

        if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) {
            keyUp.flags = targetFlags
            keyUp.setIntegerValueField(.eventSourceUserData, value: NativeAppSwitcher.syntheticEventUserData)
            keyUp.post(tap: .cghidEventTap)
        }

        for (modKey, modMask) in activeModifiers.reversed() {
            runningFlags.remove(modMask)
            if let modUp = CGEvent(keyboardEventSource: source, virtualKey: modKey, keyDown: false) {
                modUp.flags = runningFlags
                modUp.setIntegerValueField(.eventSourceUserData, value: NativeAppSwitcher.syntheticEventUserData)
                modUp.post(tap: .cghidEventTap)
            }
        }
    }
}
