import CoreGraphics
import Darwin
import Foundation

/// 修饰键组合位掩码（支持单修饰键或组合修饰键，纯值类型，线程安全）
public struct ModifierKeyMask: OptionSet, Equatable, Hashable, Codable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue & Self.supportedRawMask
    }

    public static let control = ModifierKeyMask(rawValue: 1 << 0)
    public static let option = ModifierKeyMask(rawValue: 1 << 1)
    public static let shift = ModifierKeyMask(rawValue: 1 << 2)
    public static let command = ModifierKeyMask(rawValue: 1 << 3)

    private static let supportedRawMask: UInt32 = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3)

    public var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if contains(.control) { flags.insert(.maskControl) }
        if contains(.option) { flags.insert(.maskAlternate) }
        if contains(.shift) { flags.insert(.maskShift) }
        if contains(.command) { flags.insert(.maskCommand) }
        return flags
    }

    /// Carbon `RegisterEventHotKey` 所需的修饰键掩码（controlKey=4096, optionKey=2048, shiftKey=512, cmdKey=256）
    public var carbonModifiers: UInt32 {
        var value: UInt32 = 0
        if contains(.control) { value |= 4096 } // controlKey
        if contains(.option) { value |= 2048 }  // optionKey
        if contains(.shift) { value |= 512 }    // shiftKey
        if contains(.command) { value |= 256 }  // cmdKey
        return value
    }

    public static func from(cgEventFlags flags: CGEventFlags) -> ModifierKeyMask {
        var mask: ModifierKeyMask = []
        if flags.contains(.maskControl) { mask.insert(.control) }
        if flags.contains(.maskAlternate) { mask.insert(.option) }
        if flags.contains(.maskShift) { mask.insert(.shift) }
        if flags.contains(.maskCommand) { mask.insert(.command) }
        return mask
    }

    /// 检查给定 CGEventFlags 是否同时按住了本掩码中的所有修饰键（不含多余其他核心修饰键）
    public func matchesExactly(_ flags: CGEventFlags) -> Bool {
        guard !isEmpty else { return false }
        return Self.from(cgEventFlags: flags) == self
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
            let held = CGEventSource.keyState(.hidSystemState, key: 0x3B)
                || CGEventSource.keyState(.hidSystemState, key: 0x3E)
            if !held { return false }
        }
        if contains(.option) {
            let held = CGEventSource.keyState(.hidSystemState, key: 0x3A)
                || CGEventSource.keyState(.hidSystemState, key: 0x3D)
            if !held { return false }
        }
        if contains(.shift) {
            let held = CGEventSource.keyState(.hidSystemState, key: 0x38)
                || CGEventSource.keyState(.hidSystemState, key: 0x3C)
            if !held { return false }
        }
        if contains(.command) {
            let held = CGEventSource.keyState(.hidSystemState, key: 0x37)
                || CGEventSource.keyState(.hidSystemState, key: 0x36)
            if !held { return false }
        }
        return true
    }
}

/// 组合快捷键定义（主键 Virtual KeyCode + 修饰键掩码）
public struct KeyCombo: Equatable, Hashable, Codable, Sendable {
    public let keyCode: UInt32
    public let modifiers: ModifierKeyMask

    public init(keyCode: UInt32, modifiers: ModifierKeyMask) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// 默认全局打开设置窗口快捷键：⌃⌥⌘,
    public static let defaultSettingsHotKey = KeyCombo(
        keyCode: 43, // kVK_ANSI_Comma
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
    private static let table: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[",
        34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space",
        50: "`", 51: "⌫", 53: "Esc",
        65: ".", 67: "*", 69: "+", 71: "⌧", 75: "/", 76: "⌤", 78: "-", 81: "=",
        82: "0", 83: "1", 84: "2", 85: "3", 86: "4", 87: "5", 88: "6", 89: "7", 91: "8", 92: "9",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
        103: "F11", 105: "F13", 107: "F14", 109: "F10", 111: "F12", 113: "F15",
        115: "↖", 116: "⇞", 117: "⌦", 118: "F4", 119: "↘", 120: "F2", 121: "⇟", 122: "F1",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]

    public static let modifierOnlyKeyCodes: Set<UInt32> = [
        0x36, 0x37, // Right/Left Command
        0x38, 0x3C, // Left/Right Shift
        0x39,       // Caps Lock
        0x3A, 0x3D, // Left/Right Option
        0x3B, 0x3E, // Left/Right Control
        0x3F        // Fn
    ]

    public static func isModifierKey(_ keyCode: UInt32) -> Bool {
        modifierOnlyKeyCodes.contains(keyCode)
    }

    public static func displaySymbol(for keyCode: UInt32) -> String {
        table[keyCode] ?? "Key \(keyCode)"
    }

    public static func isFunctionKey(_ keyCode: UInt32) -> Bool {
        let fnKeys: Set<UInt32> = [96, 97, 98, 99, 100, 101, 103, 105, 107, 109, 111, 113, 118, 120, 122]
        return fnKeys.contains(keyCode)
    }
}

/// 快捷键冲突检测结果级别
public enum ShortcutConflictSeverity: Equatable, Sendable {
    case none
    case warning
    case blocking
}

/// 快捷键冲突检测结果
public struct ShortcutConflictResult: Equatable, Sendable {
    public let severity: ShortcutConflictSeverity
    public let message: String?

    public init(severity: ShortcutConflictSeverity, message: String? = nil) {
        self.severity = severity
        self.message = message
    }

    public static let ok = ShortcutConflictResult(severity: .none, message: nil)
}

/// 外部系统快捷键描述（用于冲突检测与单元测试注入）
public struct SystemHotKeyEntry: Equatable, Sendable {
    public let name: String
    public let combo: KeyCombo

    public init(name: String, combo: KeyCombo) {
        self.name = name
        self.combo = combo
    }
}

/// 快捷键冲突检测器：覆盖应用内冲突、原生 ⌘+Tab 保留键、系统符号热键与常见 macOS 保留组合键
public enum ShortcutConflictDetector {
    /// 常见 macOS 系统级核心保留快捷键
    private static var reservedSystemCombos: [(KeyCombo, String)] {
        [
            (KeyCombo(keyCode: 48, modifiers: [.command]), L10n.string("syskey.app_switcher")),
            (KeyCombo(keyCode: 48, modifiers: [.command, .shift]), L10n.string("syskey.app_switcher_rev")),
            (KeyCombo(keyCode: 49, modifiers: [.command]), L10n.string("syskey.spotlight")),
            (KeyCombo(keyCode: 12, modifiers: [.command]), L10n.string("syskey.quit")),
            (KeyCombo(keyCode: 13, modifiers: [.command]), L10n.string("syskey.close")),
            (KeyCombo(keyCode: 4, modifiers: [.command]), L10n.string("syskey.hide")),
            (KeyCombo(keyCode: 46, modifiers: [.command]), L10n.string("syskey.minimize")),
            (KeyCombo(keyCode: 43, modifiers: [.command]), L10n.string("syskey.settings")),
            (KeyCombo(keyCode: 8, modifiers: [.command]), L10n.string("syskey.copy")),
            (KeyCombo(keyCode: 9, modifiers: [.command]), L10n.string("syskey.paste")),
            (KeyCombo(keyCode: 7, modifiers: [.command]), L10n.string("syskey.cut")),
            (KeyCombo(keyCode: 6, modifiers: [.command]), L10n.string("syskey.undo")),
            (KeyCombo(keyCode: 0, modifiers: [.command]), L10n.string("syskey.select_all")),
            (KeyCombo(keyCode: 1, modifiers: [.command]), L10n.string("syskey.save")),
            (KeyCombo(keyCode: 53, modifiers: [.command, .option]), L10n.string("syskey.force_quit")),
            (KeyCombo(keyCode: 12, modifiers: [.control, .command]), L10n.string("syskey.lock_screen")),
            (KeyCombo(keyCode: 20, modifiers: [.command, .shift]), L10n.string("syskey.screenshot_full")),
            (KeyCombo(keyCode: 21, modifiers: [.command, .shift]), L10n.string("syskey.screenshot_area")),
            (KeyCombo(keyCode: 23, modifiers: [.command, .shift]), L10n.string("syskey.screenshot_ui"))
        ]
    }

    /// 需要动态查询的 macOS SkyLight 符号热键 ID 及其可读名称
    private static var symbolicHotKeyCatalog: [(Int32, String)] {
        [
            (60, L10n.string("syskey.sym.prev_input")),
            (61, L10n.string("syskey.sym.next_input")),
            (64, L10n.string("syskey.sym.spotlight")),
            (65, L10n.string("syskey.sym.finder_search")),
            (79, L10n.string("syskey.sym.space_left")),
            (81, L10n.string("syskey.sym.space_right")),
            (28, L10n.string("syskey.sym.screen_file")),
            (29, L10n.string("syskey.sym.area_file")),
            (30, L10n.string("syskey.sym.screen_clip")),
            (31, L10n.string("syskey.sym.area_clip")),
            (184, L10n.string("syskey.sym.screenshot_options"))
        ]
    }

    /// 检测「桌面切换触发修饰键」冲突（允许空掩码 = 无需快捷键直接滚动）
    public static func validateSpaceSwitchModifier(
        _ candidate: ModifierKeyMask,
        appSwitchModifier: ModifierKeyMask,
        appSwitchEnabled: Bool,
        bypassModifier: ModifierKeyMask
    ) -> ShortcutConflictResult {
        if appSwitchEnabled && candidate == appSwitchModifier {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.space_same_as_app", appSwitchModifier.displayName)
            )
        }
        if !bypassModifier.isEmpty && candidate.isSuperset(of: bypassModifier) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.same_as_bypass", bypassModifier.displayName)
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

    /// 检测「应用切换触发修饰键」冲突（允许空掩码 = 无需快捷键直接滚动）
    public static func validateAppSwitchModifier(
        _ candidate: ModifierKeyMask,
        spaceSwitchModifier: ModifierKeyMask,
        spaceSwitchEnabled: Bool = true,
        bypassModifier: ModifierKeyMask
    ) -> ShortcutConflictResult {
        if spaceSwitchEnabled && candidate == spaceSwitchModifier {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.app_same_as_space", spaceSwitchModifier.displayName)
            )
        }
        if !bypassModifier.isEmpty && candidate.isSuperset(of: bypassModifier) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.same_as_bypass", bypassModifier.displayName)
            )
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
        if candidate.isEmpty {
            return .ok
        }
        if spaceSwitchEnabled && spaceSwitchModifier.isSuperset(of: candidate) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.bypass_same_as_space", spaceSwitchModifier.displayName)
            )
        }
        if appSwitchEnabled && appSwitchModifier.isSuperset(of: candidate) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.bypass_same_as_app", appSwitchModifier.displayName)
            )
        }
        return .ok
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
        case 36, 76:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_return"))
        case 48:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_tab"))
        case 12:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_q"))
        case 4:
            return ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_h"))
        default:
            return .ok
        }
    }

    /// 检测「全局打开设置窗口」组合快捷键冲突
    public static func validateGlobalSettingsHotKey(
        _ candidate: KeyCombo,
        systemHotKeys: [SystemHotKeyEntry]? = nil
    ) -> ShortcutConflictResult {
        if KeyCodeFormatter.isModifierKey(candidate.keyCode) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.string("conflict.global_modifier_only")
            )
        }

        let hasPrimaryModifier = candidate.modifiers.contains(.command)
            || candidate.modifiers.contains(.option)
            || candidate.modifiers.contains(.control)
        if !hasPrimaryModifier && !KeyCodeFormatter.isFunctionKey(candidate.keyCode) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.string("conflict.global_need_modifier")
            )
        }

        // 1. 静态常见 macOS 核心保留组合键
        if let (_, description) = reservedSystemCombos.first(where: { $0.0 == candidate }) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.global_reserved", description)
            )
        }

        // 2. 动态读取当前 macOS 已启用的系统符号热键（如桌面切换、Spotlight、输入法、截屏）
        let activeSystemHotKeys = systemHotKeys ?? currentEnabledSystemHotKeys()
        if let matched = activeSystemHotKeys.first(where: { $0.combo == candidate }) {
            return ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.global_system", matched.name)
            )
        }

        return .ok
    }

    /// 通过 SkyLight 动态读取当前 macOS 启用的系统符号热键列表
    public static func currentEnabledSystemHotKeys() -> [SystemHotKeyEntry] {
        typealias GetSymbolicHotKeyFn = @convention(c) (
            Int32,
            UnsafeMutablePointer<UInt16>?,
            UnsafeMutablePointer<UInt16>?,
            UnsafeMutablePointer<UInt32>?
        ) -> Int32
        typealias IsSymbolicHotKeyEnabledFn = @convention(c) (Int32) -> Bool

        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let getSym = dlsym(handle, "CGSGetSymbolicHotKeyValue"),
              let enabledSym = dlsym(handle, "CGSIsSymbolicHotKeyEnabled") else {
            return []
        }

        let getFn = unsafeBitCast(getSym, to: GetSymbolicHotKeyFn.self)
        let isEnabledFn = unsafeBitCast(enabledSym, to: IsSymbolicHotKeyEnabledFn.self)

        var entries: [SystemHotKeyEntry] = []
        for (hotKeyID, name) in symbolicHotKeyCatalog {
            guard isEnabledFn(hotKeyID) else { continue }
            var keyEquivalent: UInt16 = 0
            var virtualKeyCode: UInt16 = 0
            var modifierFlags: UInt32 = 0
            let status = getFn(hotKeyID, &keyEquivalent, &virtualKeyCode, &modifierFlags)
            guard status == 0, virtualKeyCode != 0xFFFF else { continue }

            let cgFlags = CGEventFlags(rawValue: UInt64(modifierFlags))
            let modifiers = ModifierKeyMask.from(cgEventFlags: cgFlags)
            entries.append(
                SystemHotKeyEntry(
                    name: name,
                    combo: KeyCombo(keyCode: UInt32(virtualKeyCode), modifiers: modifiers)
                )
            )
        }
        return entries
    }
}
