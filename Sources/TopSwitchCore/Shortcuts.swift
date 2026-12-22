import CoreGraphics
import Foundation

/// 修饰键组合位掩码（支持单修饰键或组合修饰键，纯值类型，线程安全）
public struct ModifierKeyMask: OptionSet, Equatable, Hashable, Codable, Sendable {
    /// 原始位掩码值
    public let rawValue: UInt32

    /// 初始化修饰键掩码并过滤不支持的高位
    public init(rawValue: UInt32) {
        self.rawValue = rawValue & Self.supportedRawMask
    }

    /// Control 修饰键
    public static let control = ModifierKeyMask(rawValue: 1 << 0)
    /// Option 修饰键
    public static let option = ModifierKeyMask(rawValue: 1 << 1)
    /// Shift 修饰键
    public static let shift = ModifierKeyMask(rawValue: 1 << 2)
    /// Command 修饰键
    public static let command = ModifierKeyMask(rawValue: 1 << 3)

    private static let supportedRawMask: UInt32 = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3)

    /// 对应的 Quartz `CGEventFlags`
    public var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if contains(.control) { flags.insert(.maskControl) }
        if contains(.option) { flags.insert(.maskAlternate) }
        if contains(.shift) { flags.insert(.maskShift) }
        if contains(.command) { flags.insert(.maskCommand) }
        return flags
    }

    /// Carbon `RegisterEventHotKey` 所需的修饰键掩码
    public var carbonModifiers: UInt32 {
        var value: UInt32 = 0
        if contains(.control) { value |= CarbonModifierMask.control }
        if contains(.option) { value |= CarbonModifierMask.option }
        if contains(.shift) { value |= CarbonModifierMask.shift }
        if contains(.command) { value |= CarbonModifierMask.command }
        return value
    }

    /// 从 Quartz `CGEventFlags` 提取受支持的修饰键掩码
    public static func from(cgEventFlags flags: CGEventFlags) -> ModifierKeyMask {
        var mask: ModifierKeyMask = []
        if flags.contains(.maskControl) { mask.insert(.control) }
        if flags.contains(.maskAlternate) { mask.insert(.option) }
        if flags.contains(.maskShift) { mask.insert(.shift) }
        if flags.contains(.maskCommand) { mask.insert(.command) }
        return mask
    }

    /// 检查给定 CGEventFlags 是否至少按住了本掩码中的所有修饰键
    public func isHeld(in flags: CGEventFlags) -> Bool {
        guard !isEmpty else { return false }
        return Self.from(cgEventFlags: flags).isSuperset(of: self)
    }

    /// 键帽符号数组（按 Apple HIG 顺序：⌃ ⌥ ⇧ ⌘）
    public var keycapSymbols: [String] {
        var result: [String] = []
        if contains(.control) { result.append("⌃") }
        if contains(.option) { result.append("⌥") }
        if contains(.shift) { result.append("⇧") }
        if contains(.command) { result.append("⌘") }
        return result
    }

    /// 紧凑符号字符串，例如 "⌥" 或 "⌃⌥"
    public var compactSymbols: String {
        isEmpty ? L10n.string("shortcuts.modifier.none_compact") : keycapSymbols.joined()
    }

    /// 完整可读名称，例如 "⌥ Option" 或 "⌃ Control + ⌥ Option"
    public var displayName: String {
        guard !isEmpty else { return L10n.string("shortcuts.modifier.none_display") }
        var parts: [String] = []
        if contains(.control) { parts.append("⌃ Control") }
        if contains(.option) { parts.append("⌥ Option") }
        if contains(.shift) { parts.append("⇧ Shift") }
        if contains(.command) { parts.append("⌘ Command") }
        return parts.joined(separator: " + ")
    }

    /// 硬件级物理按键检测（供 EventTap 兜底轮询，判断用户是否已物理松开任一修饰键）
    public func isPhysicallyHeld() -> Bool {
        guard !isEmpty else { return false }
        if contains(.control) {
            let held =
                CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.leftControl))
                || CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.rightControl))
            if !held { return false }
        }
        if contains(.option) {
            let held =
                CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.leftOption))
                || CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.rightOption))
            if !held { return false }
        }
        if contains(.shift) {
            let held =
                CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.leftShift))
                || CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.rightShift))
            if !held { return false }
        }
        if contains(.command) {
            let held =
                CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.leftCommand))
                || CGEventSource.keyState(.hidSystemState, key: CGKeyCode(VirtualKeyCode.rightCommand))
            if !held { return false }
        }
        return true
    }
}

/// 组合快捷键定义（主键 Virtual KeyCode + 修饰键掩码）
public struct KeyCombo: Equatable, Hashable, Codable, Sendable {
    /// 主键 ANSI 虚拟键码
    public let keyCode: UInt32
    /// 修饰键位掩码
    public let modifiers: ModifierKeyMask

    /// 初始化组合快捷键
    public init(keyCode: UInt32, modifiers: ModifierKeyMask) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// 默认全局打开设置窗口快捷键：⌃⌥⌘,
    public static let defaultSettingsHotKey = KeyCombo(
        keyCode: VirtualKeyCode.ansiComma,
        modifiers: [.control, .option, .command]
    )

    /// 键帽数组，例如 ["⌃", "⌥", "⌘", ","]
    public var keycapSymbols: [String] {
        modifiers.keycapSymbols + [KeyCodeFormatter.displaySymbol(for: keyCode)]
    }

    /// 紧凑文本描述，例如 "⌃⌥⌘,"
    public var displayString: String {
        keycapSymbols.joined()
    }
}

/// 虚拟键码到可读符号的映射表（ANSI 布局，纯 Swift 零 Carbon UI 依赖）
public enum KeyCodeFormatter {
    private static let functionKeyTable: [UInt32: String] = [
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
        103: "F11", 105: "F13", 107: "F14", 109: "F10", 111: "F12", 113: "F15",
        118: "F4", 120: "F2", 122: "F1"
    ]

    private static let staticSymbolTable: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[",
        34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥",
        50: "`", 51: "⌫", 53: "Esc",
        65: ".", 67: "*", 69: "+", 71: "⌧", 75: "/", 76: "⌤", 78: "-", 81: "=",
        82: "0", 83: "1", 84: "2", 85: "3", 86: "4", 87: "5", 88: "6", 89: "7", 91: "8", 92: "9",
        115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ].merging(functionKeyTable) { _, fn in fn }

    /// 纯修饰键对应的虚拟键码集合
    public static let modifierOnlyKeyCodes: Set<UInt32> = [
        VirtualKeyCode.rightCommand,
        VirtualKeyCode.leftCommand,
        VirtualKeyCode.leftShift,
        VirtualKeyCode.rightShift,
        VirtualKeyCode.capsLock,
        VirtualKeyCode.leftOption,
        VirtualKeyCode.rightOption,
        VirtualKeyCode.leftControl,
        VirtualKeyCode.rightControl,
        VirtualKeyCode.function
    ]

    /// 判断给定虚拟键码是否为纯修饰键
    public static func isModifierKey(_ keyCode: UInt32) -> Bool {
        modifierOnlyKeyCodes.contains(keyCode)
    }

    /// 返回虚拟键码对应的本地化可读符号
    public static func displaySymbol(for keyCode: UInt32) -> String {
        if keyCode == VirtualKeyCode.space {
            return L10n.string("key.space")
        }
        return staticSymbolTable[keyCode] ?? L10n.format("key.unknown", Int(keyCode))
    }

    /// 判断给定虚拟键码是否为功能键（F1–F15）
    public static func isFunctionKey(_ keyCode: UInt32) -> Bool {
        functionKeyTable[keyCode] != nil
    }
}

/// 快捷键冲突检测结果级别
public enum ShortcutConflictSeverity: Equatable, Sendable {
    /// 无冲突
    case none
    /// 仅提示警告，仍允许保存
    case warning
    /// 阻塞冲突，禁止保存或需要修正
    case blocking
}

/// 快捷键冲突检测结果
public struct ShortcutConflictResult: Equatable, Sendable {
    /// 冲突严重级别
    public let severity: ShortcutConflictSeverity
    /// 可展示给用户的冲突说明文案
    public let message: String?

    /// 初始化冲突检测结果
    public init(severity: ShortcutConflictSeverity, message: String? = nil) {
        self.severity = severity
        self.message = message
    }

    /// 无冲突结果常量
    public static let ok = ShortcutConflictResult(severity: .none, message: nil)
}

/// 外部系统快捷键描述（用于冲突检测与单元测试注入）
public struct SystemHotKeyEntry: Equatable, Sendable {
    /// 系统热键名称
    public let name: String
    /// 系统热键组合
    public let combo: KeyCombo

    /// 初始化外部系统快捷键描述
    public init(name: String, combo: KeyCombo) {
        self.name = name
        self.combo = combo
    }
}

/// 纯逻辑修饰键冲突原因（与本地化文案解耦，供校验、运行状态与单元测试共用）
package enum ModifierConflictReason: Equatable, Sendable {
    case sameAsOtherTrigger
    case maskedByBypass
    case blocksSpaceTrigger
    case blocksAppTrigger
}

/// 当前持久化配置在运行期的受阻触发项（遵循监听优先级：跳过键优先，其次应用切换优先于桌面切换）
package struct TriggerConflictStatus: Equatable, Sendable {
    package let spaceBlocked: ModifierConflictReason?
    package let appBlocked: ModifierConflictReason?

    package var hasAny: Bool { spaceBlocked != nil || appBlocked != nil }
}

/// 快捷键冲突检测器：覆盖应用内冲突、原生 ⌘+Tab 保留键、系统符号热键与常见 macOS 保留组合键
public enum ShortcutConflictDetector {
    /// 常见 macOS 系统级核心保留快捷键（静态映射至本地化 Key，仅命中冲突时才解析文案）
    private static let reservedSystemComboKeys: [KeyCombo: String] = [
        KeyCombo(keyCode: VirtualKeyCode.tab, modifiers: [.command]): "syskey.app_switcher",
        KeyCombo(keyCode: VirtualKeyCode.tab, modifiers: [.command, .shift]): "syskey.app_switcher_rev",
        KeyCombo(keyCode: VirtualKeyCode.space, modifiers: [.command]): "syskey.spotlight",
        KeyCombo(keyCode: VirtualKeyCode.ansiQ, modifiers: [.command]): "syskey.quit",
        KeyCombo(keyCode: VirtualKeyCode.ansiW, modifiers: [.command]): "syskey.close",
        KeyCombo(keyCode: VirtualKeyCode.ansiH, modifiers: [.command]): "syskey.hide",
        KeyCombo(keyCode: VirtualKeyCode.ansiM, modifiers: [.command]): "syskey.minimize",
        KeyCombo(keyCode: VirtualKeyCode.ansiComma, modifiers: [.command]): "syskey.settings",
        KeyCombo(keyCode: VirtualKeyCode.ansiC, modifiers: [.command]): "syskey.copy",
        KeyCombo(keyCode: VirtualKeyCode.ansiV, modifiers: [.command]): "syskey.paste",
        KeyCombo(keyCode: VirtualKeyCode.ansiX, modifiers: [.command]): "syskey.cut",
        KeyCombo(keyCode: VirtualKeyCode.ansiZ, modifiers: [.command]): "syskey.undo",
        KeyCombo(keyCode: VirtualKeyCode.ansiA, modifiers: [.command]): "syskey.select_all",
        KeyCombo(keyCode: VirtualKeyCode.ansiS, modifiers: [.command]): "syskey.save",
        KeyCombo(keyCode: VirtualKeyCode.escape, modifiers: [.command, .option]): "syskey.force_quit",
        KeyCombo(keyCode: VirtualKeyCode.ansiQ, modifiers: [.control, .command]): "syskey.lock_screen",
        KeyCombo(keyCode: VirtualKeyCode.ansi3, modifiers: [.command, .shift]): "syskey.screenshot_full",
        KeyCombo(keyCode: VirtualKeyCode.ansi4, modifiers: [.command, .shift]): "syskey.screenshot_area",
        KeyCombo(keyCode: VirtualKeyCode.ansi5, modifiers: [.command, .shift]): "syskey.screenshot_ui"
    ]

    /// 需要动态查询的 macOS SkyLight 符号热键 ID 及其本地化 Key（按检测优先级排列）
    private static let symbolicHotKeyCatalog: [(id: Int32, nameKey: String)] = [
        (SymbolicHotKeyID.previousInputSource, "syskey.sym.prev_input"),
        (SymbolicHotKeyID.nextInputSource, "syskey.sym.next_input"),
        (SymbolicHotKeyID.spotlight, "syskey.sym.spotlight"),
        (SymbolicHotKeyID.finderSearch, "syskey.sym.finder_search"),
        (SymbolicHotKeyID.moveLeftASpace, "syskey.sym.space_left"),
        (SymbolicHotKeyID.moveRightASpace, "syskey.sym.space_right"),
        (SymbolicHotKeyID.screenToFile, "syskey.sym.screen_file"),
        (SymbolicHotKeyID.areaToFile, "syskey.sym.area_file"),
        (SymbolicHotKeyID.screenToClipboard, "syskey.sym.screen_clip"),
        (SymbolicHotKeyID.areaToClipboard, "syskey.sym.area_clip"),
        (SymbolicHotKeyID.screenshotOptions, "syskey.sym.screenshot_options")
    ]

    /// 跳过键是否会覆盖给定触发键（空跳过键永不覆盖）
    package static func isMasked(_ trigger: ModifierKeyMask, byBypass bypass: ModifierKeyMask) -> Bool {
        !bypass.isEmpty && trigger.isSuperset(of: bypass)
    }

    /// 候选触发修饰键的基础阻塞冲突判定（纯逻辑，不含文案）
    package static func triggerConflict(
        for candidate: ModifierKeyMask,
        against otherTrigger: ModifierKeyMask,
        otherEnabled: Bool,
        bypassModifier: ModifierKeyMask
    ) -> ModifierConflictReason? {
        if otherEnabled && candidate == otherTrigger {
            return .sameAsOtherTrigger
        }
        if isMasked(candidate, byBypass: bypassModifier) {
            return .maskedByBypass
        }
        return nil
    }

    /// 候选跳过修饰键的基础阻塞冲突判定（纯逻辑，不含文案）
    package static func bypassConflict(
        for candidate: ModifierKeyMask,
        spaceSwitchModifier: ModifierKeyMask,
        spaceSwitchEnabled: Bool,
        appSwitchModifier: ModifierKeyMask,
        appSwitchEnabled: Bool
    ) -> ModifierConflictReason? {
        guard !candidate.isEmpty else { return nil }
        if spaceSwitchEnabled && spaceSwitchModifier.isSuperset(of: candidate) {
            return .blocksSpaceTrigger
        }
        if appSwitchEnabled && appSwitchModifier.isSuperset(of: candidate) {
            return .blocksAppTrigger
        }
        return nil
    }

    /// 运行期配置受阻判定：与 ScrollGestureRecognizer.target 一致，先判定跳过键覆盖，再判定同键时应用优先于桌面。
    package static func runtimeBlockedTriggers(in config: RecognizerConfig) -> TriggerConflictStatus {
        let spaceBlocked: ModifierConflictReason?
        if !config.enableSpaceSwitching {
            spaceBlocked = nil
        } else if isMasked(config.spaceSwitchModifier, byBypass: config.scrollBypassModifier) {
            spaceBlocked = .maskedByBypass
        } else if config.enableAppSwitching && config.spaceSwitchModifier == config.appSwitchModifier {
            spaceBlocked = .sameAsOtherTrigger
        } else {
            spaceBlocked = nil
        }
        let appBlocked: ModifierConflictReason? =
            config.enableAppSwitching
                && isMasked(config.appSwitchModifier, byBypass: config.scrollBypassModifier)
            ? .maskedByBypass
            : nil
        return TriggerConflictStatus(spaceBlocked: spaceBlocked, appBlocked: appBlocked)
    }

    /// 已生效配置在运行期的诊断提示（与 runtimeBlockedTriggers 同源，保证行内提示与辅助功能说明一致）
    package static func runtimeTriggerConflict(
        forApps apps: Bool,
        in config: RecognizerConfig
    ) -> ShortcutConflictResult? {
        let status = runtimeBlockedTriggers(in: config)
        let reason = apps ? status.appBlocked : status.spaceBlocked
        switch reason {
        case .maskedByBypass:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.same_as_bypass", config.scrollBypassModifier.displayName)
            )
        case .sameAsOtherTrigger:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.space_same_as_app", config.appSwitchModifier.displayName)
            )
        default:
            return nil
        }
    }

    /// 检测「桌面切换触发修饰键」冲突（允许空掩码 = 无需快捷键直接滚动）
    public static func validateSpaceSwitchModifier(
        _ candidate: ModifierKeyMask,
        appSwitchModifier: ModifierKeyMask,
        appSwitchEnabled: Bool,
        bypassModifier: ModifierKeyMask
    ) -> ShortcutConflictResult {
        switch triggerConflict(
            for: candidate,
            against: appSwitchModifier,
            otherEnabled: appSwitchEnabled,
            bypassModifier: bypassModifier
        ) {
        case .sameAsOtherTrigger:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.space_same_as_app", appSwitchModifier.displayName)
            )
        case .maskedByBypass:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.same_as_bypass", bypassModifier.displayName)
            )
        default:
            break
        }
        if candidate == .command {
            return ShortcutConflictResult(
                severity: .warning,
                message: L10n.string("conflict.command_warning")
            )
        }
        return .ok
    }

    /// 检测「应用切换触发修饰键」冲突（允许空掩码 = 无需快捷键直接滚动）
    public static func validateAppSwitchModifier(
        _ candidate: ModifierKeyMask,
        spaceSwitchModifier: ModifierKeyMask,
        spaceSwitchEnabled: Bool = true,
        bypassModifier: ModifierKeyMask
    ) -> ShortcutConflictResult {
        switch triggerConflict(
            for: candidate,
            against: spaceSwitchModifier,
            otherEnabled: spaceSwitchEnabled,
            bypassModifier: bypassModifier
        ) {
        case .sameAsOtherTrigger:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.app_same_as_space", spaceSwitchModifier.displayName)
            )
        case .maskedByBypass:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.same_as_bypass", bypassModifier.displayName)
            )
        default:
            break
        }
        if candidate.isEmpty {
            return ShortcutConflictResult(
                severity: .warning,
                message: L10n.string("conflict.app_direct_info")
            )
        }
        if candidate == .command {
            return ShortcutConflictResult(
                severity: .warning,
                message: L10n.string("conflict.command_warning")
            )
        }
        return .ok
    }

    /// 检测「临时跳过菜单栏切屏」修饰键冲突
    public static func validateBypassModifier(
        _ candidate: ModifierKeyMask,
        spaceSwitchModifier: ModifierKeyMask,
        spaceSwitchEnabled: Bool = true,
        appSwitchModifier: ModifierKeyMask,
        appSwitchEnabled: Bool
    ) -> ShortcutConflictResult {
        switch bypassConflict(
            for: candidate,
            spaceSwitchModifier: spaceSwitchModifier,
            spaceSwitchEnabled: spaceSwitchEnabled,
            appSwitchModifier: appSwitchModifier,
            appSwitchEnabled: appSwitchEnabled
        ) {
        case .blocksSpaceTrigger:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.bypass_same_as_space", spaceSwitchModifier.displayName)
            )
        case .blocksAppTrigger:
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.bypass_same_as_app", appSwitchModifier.displayName)
            )
        default:
            return .ok
        }
    }

    /// 检测「取消应用切换」按键冲突
    public static func validateCancelKeyCode(_ keyCode: UInt32) -> ShortcutConflictResult {
        if KeyCodeFormatter.isModifierKey(keyCode) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.string("conflict.cancel_modifier_only")
            )
        }
        switch keyCode {
        case VirtualKeyCode.returnKey, VirtualKeyCode.keypadEnter:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_return"))
        case VirtualKeyCode.tab:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_tab"))
        case VirtualKeyCode.ansiQ:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_q"))
        case VirtualKeyCode.ansiH:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_h"))
        default:
            return .ok
        }
    }

    /// 检测「全局打开设置窗口」组合快捷键冲突
    public static func validateGlobalSettingsHotKey(
        _ candidate: KeyCombo,
        systemHotKeys: [SystemHotKeyEntry]? = nil,
        bridge: any SkyLightBridging = SkyLightHotKeyBridge.shared
    ) -> ShortcutConflictResult {
        if KeyCodeFormatter.isModifierKey(candidate.keyCode) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.string("conflict.global_modifier_only")
            )
        }

        let hasPrimaryModifier =
            candidate.modifiers.contains(.command)
            || candidate.modifiers.contains(.option)
            || candidate.modifiers.contains(.control)
        if !hasPrimaryModifier && !KeyCodeFormatter.isFunctionKey(candidate.keyCode) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.string("conflict.global_need_modifier")
            )
        }

        if let nameKey = reservedSystemComboKeys[candidate] {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.global_reserved", L10n.string(nameKey))
            )
        }

        if let systemHotKeys {
            if let matched = systemHotKeys.first(where: { $0.combo == candidate }) {
                return ShortcutConflictResult(
                    severity: .blocking,
                    message: L10n.format("conflict.global_system", matched.name)
                )
            }
            return .ok
        }

        guard bridge.isAvailable else { return .ok }
        for entry in symbolicHotKeyCatalog {
            guard enabledSystemHotKeyCombo(for: entry.id, using: bridge) == candidate else { continue }
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.global_system", L10n.string(entry.nameKey))
            )
        }

        return .ok
    }

    private static func enabledSystemHotKeyCombo(
        for hotKeyID: Int32,
        using bridge: any SkyLightBridging
    ) -> KeyCombo? {
        guard let binding = bridge.readHotKeyBinding(id: hotKeyID, enabledOnly: true) else { return nil }
        return KeyCombo(
            keyCode: UInt32(binding.keyCode),
            modifiers: ModifierKeyMask.from(cgEventFlags: binding.flags)
        )
    }
}
