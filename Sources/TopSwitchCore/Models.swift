import Combine
import Foundation
import os

/// 桌面切换方向
public enum SpaceDirection: String, Equatable, Sendable {
    case left
    case right

    public var displayName: String {
        switch self {
        case .left:
            return L10n.string("direction.space.left")
        case .right:
            return L10n.string("direction.space.right")
        }
    }

    public var arrowSymbol: String {
        switch self {
        case .left:
            return "←"
        case .right:
            return "→"
        }
    }

    public var flipped: SpaceDirection {
        switch self {
        case .left:
            return .right
        case .right:
            return .left
        }
    }
}

/// 修饰键 + 滚动应用切换步进方向
public enum AppSwitchDirection: String, Equatable, Sendable {
    case next
    case previous

    public var stepOffset: Int {
        switch self {
        case .next:
            return 1
        case .previous:
            return -1
        }
    }

    public var flipped: AppSwitchDirection {
        switch self {
        case .next:
            return .previous
        case .previous:
            return .next
        }
    }
}

/// 不可变识别器配置快照，供 CGEventTap 线程安全读取
public struct RecognizerConfig: Equatable, Sendable {
    public var isEnabled: Bool

    // 桌面切换方向反转（鼠标 & 触控板，上下 & 左右独立）
    public var invertWheelVertical: Bool
    public var invertWheelHorizontal: Bool
    public var invertSwipeVertical: Bool
    public var invertSwipeHorizontal: Bool

    // 应用切换方向反转（鼠标 & 触控板，上下 & 左右独立）
    public var invertAppSwitchWheelVertical: Bool
    public var invertAppSwitchWheelHorizontal: Bool
    public var invertAppSwitchSwipeVertical: Bool
    public var invertAppSwitchSwipeHorizontal: Bool

    public var wheelCooldownSeconds: TimeInterval
    public var swipeThresholdPt: Double
    public var consumeScrollEvent: Bool
    public var bypassWithOptionKey: Bool
    public var enableSpaceSwitching: Bool
    public var optionScrollSwitchesApps: Bool

    // 自定义按键与修饰键（空掩码 / nil 表示无需快捷键或已清空）
    public var spaceSwitchModifier: ModifierKeyMask
    public var appSwitchModifier: ModifierKeyMask
    public var scrollBypassModifier: ModifierKeyMask
    public var appSwitchCancelKeyCode: UInt32?

    public static let defaultWheelCooldownSeconds: TimeInterval = 0.25
    public static let wheelCooldownRange: ClosedRange<TimeInterval> = 0.10...0.60
    public static let defaultSwipeThresholdPt: Double = 22.0
    public static let swipeThresholdRange: ClosedRange<Double> = 8.0...60.0
    public static let defaultSpaceSwitchModifier: ModifierKeyMask = []
    public static let defaultAppSwitchModifier: ModifierKeyMask = .option
    public static let defaultScrollBypassModifier: ModifierKeyMask = []
    public static let defaultAppSwitchCancelKeyCode: UInt32? = 53 // Esc

    public init(
        isEnabled: Bool = true,
        invertWheelVertical: Bool = false,
        invertWheelHorizontal: Bool = false,
        invertSwipeVertical: Bool = false,
        invertSwipeHorizontal: Bool = false,
        invertAppSwitchWheelVertical: Bool = false,
        invertAppSwitchWheelHorizontal: Bool = false,
        invertAppSwitchSwipeVertical: Bool = false,
        invertAppSwitchSwipeHorizontal: Bool = false,
        wheelCooldownSeconds: TimeInterval = RecognizerConfig.defaultWheelCooldownSeconds,
        swipeThresholdPt: Double = RecognizerConfig.defaultSwipeThresholdPt,
        consumeScrollEvent: Bool = true,
        bypassWithOptionKey: Bool = true,
        enableSpaceSwitching: Bool = true,
        optionScrollSwitchesApps: Bool = true,
        spaceSwitchModifier: ModifierKeyMask = RecognizerConfig.defaultSpaceSwitchModifier,
        appSwitchModifier: ModifierKeyMask = RecognizerConfig.defaultAppSwitchModifier,
        scrollBypassModifier: ModifierKeyMask = RecognizerConfig.defaultScrollBypassModifier,
        appSwitchCancelKeyCode: UInt32? = RecognizerConfig.defaultAppSwitchCancelKeyCode
    ) {
        self.isEnabled = isEnabled
        self.invertWheelVertical = invertWheelVertical
        self.invertWheelHorizontal = invertWheelHorizontal
        self.invertSwipeVertical = invertSwipeVertical
        self.invertSwipeHorizontal = invertSwipeHorizontal
        self.invertAppSwitchWheelVertical = invertAppSwitchWheelVertical
        self.invertAppSwitchWheelHorizontal = invertAppSwitchWheelHorizontal
        self.invertAppSwitchSwipeVertical = invertAppSwitchSwipeVertical
        self.invertAppSwitchSwipeHorizontal = invertAppSwitchSwipeHorizontal
        self.wheelCooldownSeconds = Self.normalizedCooldown(wheelCooldownSeconds)
        self.swipeThresholdPt = Self.normalizedThreshold(swipeThresholdPt)
        self.consumeScrollEvent = consumeScrollEvent
        self.bypassWithOptionKey = bypassWithOptionKey
        self.enableSpaceSwitching = enableSpaceSwitching
        self.optionScrollSwitchesApps = optionScrollSwitchesApps
        self.spaceSwitchModifier = spaceSwitchModifier
        self.appSwitchModifier = appSwitchModifier
        self.scrollBypassModifier = scrollBypassModifier
        self.appSwitchCancelKeyCode = appSwitchCancelKeyCode
    }

    fileprivate static func normalizedCooldown(_ value: TimeInterval) -> TimeInterval {
        guard value.isFinite else { return defaultWheelCooldownSeconds }
        return min(max(value, wheelCooldownRange.lowerBound), wheelCooldownRange.upperBound)
    }

    fileprivate static func normalizedThreshold(_ value: Double) -> Double {
        guard value.isFinite else { return defaultSwipeThresholdPt }
        return min(max(value, swipeThresholdRange.lowerBound), swipeThresholdRange.upperBound)
    }
}

/// 持久化设置与线程安全快照容器
public final class TopSwitchSettings: ObservableObject {
    private enum Keys {
        static let isEnabled = "topswitch.isEnabled"
        static let legacyInvertWheelDirection = "topswitch.invertWheelDirection"
        static let legacyInvertSwipeDirection = "topswitch.invertSwipeDirection"

        // 桌面切换方向反转
        static let invertWheelVertical = "topswitch.invertWheelVertical"
        static let invertWheelHorizontal = "topswitch.invertWheelHorizontal"
        static let invertSwipeVertical = "topswitch.invertSwipeVertical"
        static let invertSwipeHorizontal = "topswitch.invertSwipeHorizontal"

        // 应用切换方向反转
        static let invertAppSwitchWheelVertical = "topswitch.invertAppSwitchWheelVertical"
        static let invertAppSwitchWheelHorizontal = "topswitch.invertAppSwitchWheelHorizontal"
        static let invertAppSwitchSwipeVertical = "topswitch.invertAppSwitchSwipeVertical"
        static let invertAppSwitchSwipeHorizontal = "topswitch.invertAppSwitchSwipeHorizontal"

        static let wheelCooldownSeconds = "topswitch.wheelCooldownSeconds"
        static let swipeThresholdPt = "topswitch.swipeThresholdPt"
        static let consumeScrollEvent = "topswitch.consumeScrollEvent"
        static let bypassWithOptionKey = "topswitch.bypassWithOptionKey"
        static let hideStatusBarIcon = "topswitch.hideStatusBarIcon"
        static let showInDock = "topswitch.showInDock"
        static let appLanguage = "topswitch.appLanguage"
        static let enableSettingsHotKey = "topswitch.enableSettingsHotKey"
        static let enableSpaceSwitching = "topswitch.enableSpaceSwitching"
        static let optionScrollSwitchesApps = "topswitch.optionScrollSwitchesApps"

        // 自定义快捷键与修饰键
        static let spaceSwitchModifierRaw = "topswitch.spaceSwitchModifierRaw"
        static let appSwitchModifierRaw = "topswitch.appSwitchModifierRaw"
        static let scrollBypassModifierRaw = "topswitch.scrollBypassModifierRaw"
        static let appSwitchCancelKeyCode = "topswitch.appSwitchCancelKeyCode"
        static let settingsHotKeyKeyCode = "topswitch.settingsHotKeyKeyCode"
        static let settingsHotKeyModifiersRaw = "topswitch.settingsHotKeyModifiersRaw"
    }

    private let defaults: UserDefaults
    private let syncsGlobalLanguage: Bool
    private var snapshotLock = os_unfair_lock_s()
    private var cachedConfig: RecognizerConfig
    private var defersSnapshot = false

    @Published public var isEnabled: Bool {
        willSet {
            // Combine 会在属性写入前同步通知订阅者，启动监听时必须能读取到新的开关值。
            os_unfair_lock_lock(&snapshotLock)
            cachedConfig.isEnabled = newValue
            os_unfair_lock_unlock(&snapshotLock)
        }
        didSet {
            defaults.set(isEnabled, forKey: Keys.isEnabled)
        }
    }

    @Published public var invertWheelVertical: Bool {
        didSet {
            defaults.set(invertWheelVertical, forKey: Keys.invertWheelVertical)
            syncSnapshot()
        }
    }

    @Published public var invertWheelHorizontal: Bool {
        didSet {
            defaults.set(invertWheelHorizontal, forKey: Keys.invertWheelHorizontal)
            syncSnapshot()
        }
    }

    @Published public var invertSwipeVertical: Bool {
        didSet {
            defaults.set(invertSwipeVertical, forKey: Keys.invertSwipeVertical)
            syncSnapshot()
        }
    }

    @Published public var invertSwipeHorizontal: Bool {
        didSet {
            defaults.set(invertSwipeHorizontal, forKey: Keys.invertSwipeHorizontal)
            syncSnapshot()
        }
    }

    @Published public var invertAppSwitchWheelVertical: Bool {
        didSet {
            defaults.set(invertAppSwitchWheelVertical, forKey: Keys.invertAppSwitchWheelVertical)
            syncSnapshot()
        }
    }

    @Published public var invertAppSwitchWheelHorizontal: Bool {
        didSet {
            defaults.set(invertAppSwitchWheelHorizontal, forKey: Keys.invertAppSwitchWheelHorizontal)
            syncSnapshot()
        }
    }

    @Published public var invertAppSwitchSwipeVertical: Bool {
        didSet {
            defaults.set(invertAppSwitchSwipeVertical, forKey: Keys.invertAppSwitchSwipeVertical)
            syncSnapshot()
        }
    }

    @Published public var invertAppSwitchSwipeHorizontal: Bool {
        didSet {
            defaults.set(invertAppSwitchSwipeHorizontal, forKey: Keys.invertAppSwitchSwipeHorizontal)
            syncSnapshot()
        }
    }

    @Published public var wheelCooldownSeconds: TimeInterval {
        didSet {
            let clamped = RecognizerConfig.normalizedCooldown(wheelCooldownSeconds)
            if clamped != wheelCooldownSeconds {
                wheelCooldownSeconds = clamped
            }
            defaults.set(wheelCooldownSeconds, forKey: Keys.wheelCooldownSeconds)
            syncSnapshot()
        }
    }

    @Published public var swipeThresholdPt: Double {
        didSet {
            let clamped = RecognizerConfig.normalizedThreshold(swipeThresholdPt)
            if clamped != swipeThresholdPt {
                swipeThresholdPt = clamped
            }
            defaults.set(swipeThresholdPt, forKey: Keys.swipeThresholdPt)
            syncSnapshot()
        }
    }

    @Published public var consumeScrollEvent: Bool {
        didSet {
            defaults.set(consumeScrollEvent, forKey: Keys.consumeScrollEvent)
            syncSnapshot()
        }
    }

    @Published public var bypassWithOptionKey: Bool {
        didSet {
            defaults.set(bypassWithOptionKey, forKey: Keys.bypassWithOptionKey)
            syncSnapshot()
        }
    }

    @Published public var hideStatusBarIcon: Bool {
        didSet {
            defaults.set(hideStatusBarIcon, forKey: Keys.hideStatusBarIcon)
        }
    }

    @Published public var showInDock: Bool {
        didSet {
            defaults.set(showInDock, forKey: Keys.showInDock)
        }
    }

    @Published public var appLanguage: String {
        willSet {
            if syncsGlobalLanguage {
                let normalized = L10n.normalizedAppLanguageSetting(newValue)
                L10n.preferredLanguageOverride = (normalized == L10n.systemLanguageOption) ? nil : normalized
            }
        }
        didSet {
            let normalized = L10n.normalizedAppLanguageSetting(appLanguage)
            if normalized != appLanguage {
                appLanguage = normalized
                return
            }
            defaults.set(appLanguage, forKey: Keys.appLanguage)
            if syncsGlobalLanguage {
                L10n.preferredLanguageOverride = (appLanguage == L10n.systemLanguageOption) ? nil : appLanguage
            }
        }
    }

    @Published public var enableSettingsHotKey: Bool {
        didSet {
            defaults.set(enableSettingsHotKey, forKey: Keys.enableSettingsHotKey)
        }
    }

    public var spaceActivationConflict: ShortcutConflictResult? {
        let result = ShortcutConflictDetector.validateSpaceSwitchModifier(
            spaceSwitchModifier, appSwitchModifier: appSwitchModifier,
            appSwitchEnabled: optionScrollSwitchesApps, bypassModifier: scrollBypassModifier
        )
        return result.severity == .blocking ? result : nil
    }

    public var appActivationConflict: ShortcutConflictResult? {
        let result = ShortcutConflictDetector.validateAppSwitchModifier(
            appSwitchModifier, spaceSwitchModifier: spaceSwitchModifier,
            spaceSwitchEnabled: enableSpaceSwitching, bypassModifier: scrollBypassModifier
        )
        return result.severity == .blocking ? result : nil
    }

    @Published public var enableSpaceSwitching: Bool {
        willSet {
            if !newValue {
                os_unfair_lock_lock(&snapshotLock)
                cachedConfig.enableSpaceSwitching = false
                os_unfair_lock_unlock(&snapshotLock)
            }
        }
        didSet {
            if !oldValue && enableSpaceSwitching && spaceActivationConflict != nil {
                enableSpaceSwitching = false
                return
            }
            defaults.set(enableSpaceSwitching, forKey: Keys.enableSpaceSwitching)
            syncSnapshot()
        }
    }

    @Published public var optionScrollSwitchesApps: Bool {
        willSet {
            if !newValue {
                os_unfair_lock_lock(&snapshotLock)
                cachedConfig.optionScrollSwitchesApps = false
                os_unfair_lock_unlock(&snapshotLock)
            }
        }
        didSet {
            if !oldValue && optionScrollSwitchesApps && appActivationConflict != nil {
                optionScrollSwitchesApps = false
                return
            }
            defaults.set(optionScrollSwitchesApps, forKey: Keys.optionScrollSwitchesApps)
            syncSnapshot()
        }
    }

    @Published public var spaceSwitchModifier: ModifierKeyMask {
        didSet {
            defaults.set(Int(spaceSwitchModifier.rawValue), forKey: Keys.spaceSwitchModifierRaw)
            syncSnapshot()
        }
    }

    @Published public var appSwitchModifier: ModifierKeyMask {
        didSet {
            defaults.set(Int(appSwitchModifier.rawValue), forKey: Keys.appSwitchModifierRaw)
            syncSnapshot()
        }
    }

    @Published public var scrollBypassModifier: ModifierKeyMask {
        didSet {
            defaults.set(Int(scrollBypassModifier.rawValue), forKey: Keys.scrollBypassModifierRaw)
            syncSnapshot()
        }
    }

    @Published public var appSwitchCancelKeyCode: UInt32? {
        didSet {
            if let code = appSwitchCancelKeyCode {
                defaults.set(Int(code), forKey: Keys.appSwitchCancelKeyCode)
            } else {
                defaults.set(-1, forKey: Keys.appSwitchCancelKeyCode)
            }
            syncSnapshot()
        }
    }

    @Published public var settingsHotKey: KeyCombo? {
        didSet {
            if let combo = settingsHotKey {
                defaults.set(Int(combo.keyCode), forKey: Keys.settingsHotKeyKeyCode)
                defaults.set(Int(combo.modifiers.rawValue), forKey: Keys.settingsHotKeyModifiersRaw)
            } else {
                defaults.set(-1, forKey: Keys.settingsHotKeyKeyCode)
                defaults.set(0, forKey: Keys.settingsHotKeyModifiersRaw)
            }
        }
    }

    public init(userDefaults: UserDefaults = .standard, syncsGlobalLanguage: Bool? = nil) {
        self.defaults = userDefaults
        let shouldSyncGlobalLanguage = syncsGlobalLanguage ?? (userDefaults === UserDefaults.standard)
        self.syncsGlobalLanguage = shouldSyncGlobalLanguage

        let initialEnabled = userDefaults.object(forKey: Keys.isEnabled) as? Bool ?? true
        let legacyWheel = userDefaults.object(forKey: Keys.legacyInvertWheelDirection) as? Bool ?? false
        let legacySwipe = userDefaults.object(forKey: Keys.legacyInvertSwipeDirection) as? Bool ?? false

        let initialInvertWheelVertical = userDefaults.object(forKey: Keys.invertWheelVertical) as? Bool ?? legacyWheel
        let initialInvertWheelHorizontal = userDefaults.object(forKey: Keys.invertWheelHorizontal) as? Bool ?? legacyWheel
        let initialInvertSwipeVertical = userDefaults.object(forKey: Keys.invertSwipeVertical) as? Bool ?? legacySwipe
        let initialInvertSwipeHorizontal = userDefaults.object(forKey: Keys.invertSwipeHorizontal) as? Bool ?? legacySwipe

        // 仅首次读取缺失的轴时继承旧版偏好。此后单独修改桌面方向不会改变应用方向。
        func appDirection(_ key: String, inheriting value: Bool) -> Bool {
            if let stored = userDefaults.object(forKey: key) as? Bool { return stored }
            userDefaults.set(value, forKey: key)
            return value
        }
        let initialInvertAppWheelVertical = appDirection(Keys.invertAppSwitchWheelVertical, inheriting: initialInvertWheelVertical)
        let initialInvertAppWheelHorizontal = appDirection(Keys.invertAppSwitchWheelHorizontal, inheriting: initialInvertWheelHorizontal)
        let initialInvertAppSwipeVertical = appDirection(Keys.invertAppSwitchSwipeVertical, inheriting: initialInvertSwipeVertical)
        let initialInvertAppSwipeHorizontal = appDirection(Keys.invertAppSwitchSwipeHorizontal, inheriting: initialInvertSwipeHorizontal)

        let initialCooldown = userDefaults.object(forKey: Keys.wheelCooldownSeconds) as? Double ?? RecognizerConfig.defaultWheelCooldownSeconds
        let initialThreshold = userDefaults.object(forKey: Keys.swipeThresholdPt) as? Double ?? RecognizerConfig.defaultSwipeThresholdPt
        let initialConsume = userDefaults.object(forKey: Keys.consumeScrollEvent) as? Bool ?? true
        let initialBypassOption = userDefaults.object(forKey: Keys.bypassWithOptionKey) as? Bool ?? true
        let initialHideStatusBarIcon = userDefaults.object(forKey: Keys.hideStatusBarIcon) as? Bool ?? false
        let initialShowInDock = userDefaults.object(forKey: Keys.showInDock) as? Bool ?? false
        let initialAppLanguage = L10n.normalizedAppLanguageSetting(userDefaults.string(forKey: Keys.appLanguage))
        if shouldSyncGlobalLanguage {
            L10n.preferredLanguageOverride = (initialAppLanguage == L10n.systemLanguageOption) ? nil : initialAppLanguage
        }
        let initialEnableSettingsHotKey = userDefaults.object(forKey: Keys.enableSettingsHotKey) as? Bool ?? true
        let initialEnableSpaceSwitching = userDefaults.object(forKey: Keys.enableSpaceSwitching) as? Bool ?? true
        let initialOptionScrollApps = userDefaults.object(forKey: Keys.optionScrollSwitchesApps) as? Bool ?? true

        let initialSpaceSwitchMod: ModifierKeyMask = {
            if let raw = userDefaults.object(forKey: Keys.spaceSwitchModifierRaw) as? Int {
                return ModifierKeyMask(rawValue: UInt32(bitPattern: Int32(truncatingIfNeeded: raw)))
            }
            return RecognizerConfig.defaultSpaceSwitchModifier
        }()

        let initialAppSwitchMod: ModifierKeyMask = {
            if let raw = userDefaults.object(forKey: Keys.appSwitchModifierRaw) as? Int {
                return ModifierKeyMask(rawValue: UInt32(bitPattern: Int32(truncatingIfNeeded: raw)))
            }
            return RecognizerConfig.defaultAppSwitchModifier
        }()

        let initialBypassMod: ModifierKeyMask = {
            if let raw = userDefaults.object(forKey: Keys.scrollBypassModifierRaw) as? Int {
                return ModifierKeyMask(rawValue: UInt32(bitPattern: Int32(truncatingIfNeeded: raw)))
            }
            return RecognizerConfig.defaultScrollBypassModifier
        }()

        let initialCancelKeyCode: UInt32? = {
            if let raw = userDefaults.object(forKey: Keys.appSwitchCancelKeyCode) as? Int {
                if raw < 0 { return nil }
                if let key = UInt16(exactly: raw), ShortcutConflictDetector.validateCancelKeyCode(UInt32(key)).severity != .blocking {
                    return UInt32(key)
                }
            }
            return RecognizerConfig.defaultAppSwitchCancelKeyCode
        }()

        let initialSettingsHotKey: KeyCombo? = {
            if let codeRaw = userDefaults.object(forKey: Keys.settingsHotKeyKeyCode) as? Int {
                guard let key = UInt16(exactly: codeRaw) else { return nil }
                let modRaw = userDefaults.object(forKey: Keys.settingsHotKeyModifiersRaw) as? Int ?? 0
                let mods = ModifierKeyMask(rawValue: UInt32(bitPattern: Int32(truncatingIfNeeded: modRaw)))
                let combo = KeyCombo(keyCode: UInt32(key), modifiers: mods)
                // 旧配置或缺失的修饰键也必须遵守录制限制，避免全局占用普通打字键。
                let validation = ShortcutConflictDetector.validateGlobalSettingsHotKey(combo, systemHotKeys: [])
                return validation.severity == .blocking ? nil : combo
            }
            return .defaultSettingsHotKey
        }()

        let initialConfig = RecognizerConfig(
            isEnabled: initialEnabled,
            invertWheelVertical: initialInvertWheelVertical,
            invertWheelHorizontal: initialInvertWheelHorizontal,
            invertSwipeVertical: initialInvertSwipeVertical,
            invertSwipeHorizontal: initialInvertSwipeHorizontal,
            invertAppSwitchWheelVertical: initialInvertAppWheelVertical,
            invertAppSwitchWheelHorizontal: initialInvertAppWheelHorizontal,
            invertAppSwitchSwipeVertical: initialInvertAppSwipeVertical,
            invertAppSwitchSwipeHorizontal: initialInvertAppSwipeHorizontal,
            wheelCooldownSeconds: initialCooldown,
            swipeThresholdPt: initialThreshold,
            consumeScrollEvent: initialConsume,
            bypassWithOptionKey: initialBypassOption,
            enableSpaceSwitching: initialEnableSpaceSwitching,
            optionScrollSwitchesApps: initialOptionScrollApps,
            spaceSwitchModifier: initialSpaceSwitchMod,
            appSwitchModifier: initialAppSwitchMod,
            scrollBypassModifier: initialBypassMod,
            appSwitchCancelKeyCode: initialCancelKeyCode
        )

        self.cachedConfig = initialConfig
        self.isEnabled = initialConfig.isEnabled
        self.invertWheelVertical = initialConfig.invertWheelVertical
        self.invertWheelHorizontal = initialConfig.invertWheelHorizontal
        self.invertSwipeVertical = initialConfig.invertSwipeVertical
        self.invertSwipeHorizontal = initialConfig.invertSwipeHorizontal
        self.invertAppSwitchWheelVertical = initialConfig.invertAppSwitchWheelVertical
        self.invertAppSwitchWheelHorizontal = initialConfig.invertAppSwitchWheelHorizontal
        self.invertAppSwitchSwipeVertical = initialConfig.invertAppSwitchSwipeVertical
        self.invertAppSwitchSwipeHorizontal = initialConfig.invertAppSwitchSwipeHorizontal
        self.wheelCooldownSeconds = initialConfig.wheelCooldownSeconds
        self.swipeThresholdPt = initialConfig.swipeThresholdPt
        self.consumeScrollEvent = initialConfig.consumeScrollEvent
        self.bypassWithOptionKey = initialConfig.bypassWithOptionKey
        self.hideStatusBarIcon = initialHideStatusBarIcon
        self.showInDock = initialShowInDock
        self.appLanguage = initialAppLanguage
        self.enableSettingsHotKey = initialEnableSettingsHotKey
        self.enableSpaceSwitching = initialConfig.enableSpaceSwitching
        self.optionScrollSwitchesApps = initialConfig.optionScrollSwitchesApps
        self.spaceSwitchModifier = initialConfig.spaceSwitchModifier
        self.appSwitchModifier = initialConfig.appSwitchModifier
        self.scrollBypassModifier = initialConfig.scrollBypassModifier
        // 可选属性已有隐式 nil 初值。直接初始化包装器，避免读取异常旧键位时触发 didSet 覆盖磁盘记录。
        self._appSwitchCancelKeyCode = Published(initialValue: initialConfig.appSwitchCancelKeyCode)
        self._settingsHotKey = Published(initialValue: initialSettingsHotKey)
    }

    /// 线程安全获取当前配置快照
    /// 线程安全获取当前配置快照（os_unfair_lock，零 ObjC 分发）
    public func configSnapshot() -> RecognizerConfig {
        os_unfair_lock_lock(&snapshotLock)
        let snapshot = cachedConfig
        os_unfair_lock_unlock(&snapshotLock)
        return snapshot
    }

    public func resetToDefaults() {
        let defaultsConfig = RecognizerConfig()
        invertWheelVertical = defaultsConfig.invertWheelVertical
        invertWheelHorizontal = defaultsConfig.invertWheelHorizontal
        invertSwipeVertical = defaultsConfig.invertSwipeVertical
        invertSwipeHorizontal = defaultsConfig.invertSwipeHorizontal
        invertAppSwitchWheelVertical = defaultsConfig.invertAppSwitchWheelVertical
        invertAppSwitchWheelHorizontal = defaultsConfig.invertAppSwitchWheelHorizontal
        invertAppSwitchSwipeVertical = defaultsConfig.invertAppSwitchSwipeVertical
        invertAppSwitchSwipeHorizontal = defaultsConfig.invertAppSwitchSwipeHorizontal
        wheelCooldownSeconds = defaultsConfig.wheelCooldownSeconds
        swipeThresholdPt = defaultsConfig.swipeThresholdPt
        consumeScrollEvent = defaultsConfig.consumeScrollEvent
        bypassWithOptionKey = defaultsConfig.bypassWithOptionKey
        resetShortcutsToDefaults()
        enableSpaceSwitching = defaultsConfig.enableSpaceSwitching
        optionScrollSwitchesApps = defaultsConfig.optionScrollSwitchesApps
        hideStatusBarIcon = false
        showInDock = false
        appLanguage = L10n.systemLanguageOption
        isEnabled = defaultsConfig.isEnabled
    }

    /// 仅重置所有快捷键与修饰键配置
    public func resetShortcutsToDefaults() {
        spaceSwitchModifier = RecognizerConfig.defaultSpaceSwitchModifier
        appSwitchModifier = RecognizerConfig.defaultAppSwitchModifier
        scrollBypassModifier = RecognizerConfig.defaultScrollBypassModifier
        appSwitchCancelKeyCode = RecognizerConfig.defaultAppSwitchCancelKeyCode
        settingsHotKey = .defaultSettingsHotKey
        enableSettingsHotKey = true
    }

    /// 一键互换「桌面切换」与「应用切换」的触发修饰键
    public func swapSpaceAndAppModifiers() {
        // 交换途中两者会短暂相同，给事件回调只发布最终组合。
        defersSnapshot = true
        (spaceSwitchModifier, appSwitchModifier) = (appSwitchModifier, spaceSwitchModifier)
        defersSnapshot = false
        syncSnapshot()
    }

    private func syncSnapshot() {
        guard !defersSnapshot else { return }
        let next = RecognizerConfig(
            isEnabled: isEnabled,
            invertWheelVertical: invertWheelVertical,
            invertWheelHorizontal: invertWheelHorizontal,
            invertSwipeVertical: invertSwipeVertical,
            invertSwipeHorizontal: invertSwipeHorizontal,
            invertAppSwitchWheelVertical: invertAppSwitchWheelVertical,
            invertAppSwitchWheelHorizontal: invertAppSwitchWheelHorizontal,
            invertAppSwitchSwipeVertical: invertAppSwitchSwipeVertical,
            invertAppSwitchSwipeHorizontal: invertAppSwitchSwipeHorizontal,
            wheelCooldownSeconds: wheelCooldownSeconds,
            swipeThresholdPt: swipeThresholdPt,
            consumeScrollEvent: consumeScrollEvent,
            bypassWithOptionKey: bypassWithOptionKey,
            enableSpaceSwitching: enableSpaceSwitching,
            optionScrollSwitchesApps: optionScrollSwitchesApps,
            spaceSwitchModifier: spaceSwitchModifier,
            appSwitchModifier: appSwitchModifier,
            scrollBypassModifier: scrollBypassModifier,
            appSwitchCancelKeyCode: appSwitchCancelKeyCode
        )
        os_unfair_lock_lock(&snapshotLock)
        cachedConfig = next
        os_unfair_lock_unlock(&snapshotLock)
    }
}
