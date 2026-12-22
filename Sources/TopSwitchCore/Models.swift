import Combine
import Foundation
import os

/// 桌面切换方向
public enum SpaceDirection: String, Equatable, Sendable {
    /// 向左切换桌面
    case left
    /// 向右切换桌面
    case right

    /// 本地化显示名称
    public var displayName: String {
        switch self {
        case .left:
            return L10n.string("direction.space.left")
        case .right:
            return L10n.string("direction.space.right")
        }
    }
}

/// 修饰键 + 滚动应用切换步进方向
public enum AppSwitchDirection: String, Equatable, Sendable {
    /// 切换到下一个应用
    case next
    /// 切换到上一个应用
    case previous

    /// 方向步进偏移量（`+1` 或 `-1`）
    public var stepOffset: Int {
        switch self {
        case .next:
            return 1
        case .previous:
            return -1
        }
    }
}

/// 不可变识别器配置快照，供 CGEventTap 线程安全读取
public struct RecognizerConfig: Equatable, Sendable {
    /// 是否启用 TopSwitch 总开关
    public var isEnabled: Bool

    /// 鼠标垂直滚轮切桌面方向反转
    public var invertWheelVertical: Bool
    /// 鼠标水平滚轮切桌面方向反转
    public var invertWheelHorizontal: Bool
    /// 触控板垂直滑动切桌面方向反转
    public var invertSwipeVertical: Bool
    /// 触控板水平滑动切桌面方向反转
    public var invertSwipeHorizontal: Bool

    /// 鼠标垂直滚轮切应用方向反转
    public var invertAppSwitchWheelVertical: Bool
    /// 鼠标水平滚轮切应用方向反转
    public var invertAppSwitchWheelHorizontal: Bool
    /// 触控板垂直滑动切应用方向反转
    public var invertAppSwitchSwipeVertical: Bool
    /// 触控板水平滑动切应用方向反转
    public var invertAppSwitchSwipeHorizontal: Bool

    /// 鼠标滚轮切桌面冷却间隔（秒）
    public var wheelCooldownSeconds: TimeInterval
    /// 触控板滑动触发距离阈值（pt）
    public var swipeThresholdPt: Double
    /// 切桌面时是否拦截原始滚动事件
    public var consumeScrollEvent: Bool
    /// 是否启用桌面切换
    public var enableSpaceSwitching: Bool
    /// 是否启用应用切换
    public var enableAppSwitching: Bool

    /// 桌面切换触发修饰键（空掩码表示直接滚动）
    public var spaceSwitchModifier: ModifierKeyMask
    /// 应用切换触发修饰键（空掩码表示直接滚动）
    public var appSwitchModifier: ModifierKeyMask
    /// 临时跳过菜单栏切换的修饰键
    public var scrollBypassModifier: ModifierKeyMask
    /// 取消应用切换的按键虚拟键码（`nil` 表示未设置）
    public var appSwitchCancelKeyCode: UInt32?

    /// 默认滚轮冷却间隔（秒）
    public static let defaultWheelCooldownSeconds: TimeInterval = 0.25
    /// 滚轮冷却间隔允许范围（秒）
    public static let wheelCooldownRange: ClosedRange<TimeInterval> = 0.10...0.60
    /// 默认触控板触发距离（pt）
    public static let defaultSwipeThresholdPt: Double = 22.0
    /// 触控板触发距离允许范围（pt）
    public static let swipeThresholdRange: ClosedRange<Double> = 8.0...60.0
    /// 默认桌面切换触发修饰键
    public static let defaultSpaceSwitchModifier: ModifierKeyMask = []
    /// 默认应用切换触发修饰键
    public static let defaultAppSwitchModifier: ModifierKeyMask = .option
    /// 默认跳过切换修饰键
    public static let defaultScrollBypassModifier: ModifierKeyMask = []
    /// 默认取消应用切换按键（Esc）
    public static let defaultAppSwitchCancelKeyCode: UInt32? = VirtualKeyCode.escape

    /// 初始化识别器配置并自动钳制连续数值范围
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
        enableSpaceSwitching: Bool = true,
        enableAppSwitching: Bool = true,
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
        self.enableSpaceSwitching = enableSpaceSwitching
        self.enableAppSwitching = enableAppSwitching
        self.spaceSwitchModifier = spaceSwitchModifier
        self.appSwitchModifier = appSwitchModifier
        self.scrollBypassModifier = scrollBypassModifier
        self.appSwitchCancelKeyCode = appSwitchCancelKeyCode
    }

    private static func clamped(_ value: Double, to range: ClosedRange<Double>, default fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    fileprivate static func normalizedCooldown(_ value: TimeInterval) -> TimeInterval {
        clamped(value, to: wheelCooldownRange, default: defaultWheelCooldownSeconds)
    }

    fileprivate static func normalizedThreshold(_ value: Double) -> Double {
        clamped(value, to: swipeThresholdRange, default: defaultSwipeThresholdPt)
    }
}

/// 持久化设置与线程安全快照容器（主线程拥有写权限，后台监听线程通过 `configSnapshot()` 无阻塞读取）
@MainActor
public final class TopSwitchSettings: ObservableObject {
    private enum Keys {
        static let isEnabled = "topswitch.isEnabled"
        static let legacyInvertWheelDirection = "topswitch.invertWheelDirection"
        static let legacyInvertSwipeDirection = "topswitch.invertSwipeDirection"
        static let legacyBypassWithOptionKey = "topswitch.bypassWithOptionKey"

        static let invertWheelVertical = "topswitch.invertWheelVertical"
        static let invertWheelHorizontal = "topswitch.invertWheelHorizontal"
        static let invertSwipeVertical = "topswitch.invertSwipeVertical"
        static let invertSwipeHorizontal = "topswitch.invertSwipeHorizontal"

        static let invertAppSwitchWheelVertical = "topswitch.invertAppSwitchWheelVertical"
        static let invertAppSwitchWheelHorizontal = "topswitch.invertAppSwitchWheelHorizontal"
        static let invertAppSwitchSwipeVertical = "topswitch.invertAppSwitchSwipeVertical"
        static let invertAppSwitchSwipeHorizontal = "topswitch.invertAppSwitchSwipeHorizontal"

        static let wheelCooldownSeconds = "topswitch.wheelCooldownSeconds"
        static let swipeThresholdPt = "topswitch.swipeThresholdPt"
        static let consumeScrollEvent = "topswitch.consumeScrollEvent"
        static let hideStatusBarIcon = "topswitch.hideStatusBarIcon"
        static let showInDock = "topswitch.showInDock"
        static let appLanguage = "topswitch.appLanguage"
        static let enableSettingsHotKey = "topswitch.enableSettingsHotKey"
        static let enableSpaceSwitching = "topswitch.enableSpaceSwitching"
        // 保留既有持久化键名以确保跨版本偏好 100% 向后兼容
        static let enableAppSwitching = "topswitch.optionScrollSwitchesApps"

        static let spaceSwitchModifierRaw = "topswitch.spaceSwitchModifierRaw"
        static let appSwitchModifierRaw = "topswitch.appSwitchModifierRaw"
        static let scrollBypassModifierRaw = "topswitch.scrollBypassModifierRaw"
        static let appSwitchCancelKeyCode = "topswitch.appSwitchCancelKeyCode"
        static let settingsHotKeyKeyCode = "topswitch.settingsHotKeyKeyCode"
        static let settingsHotKeyModifiersRaw = "topswitch.settingsHotKeyModifiersRaw"
    }

    private typealias BoolDescriptor = (
        key: String,
        settings: ReferenceWritableKeyPath<TopSwitchSettings, Bool>,
        config: WritableKeyPath<RecognizerConfig, Bool>
    )
    private typealias ModifierDescriptor = (
        key: String,
        settings: ReferenceWritableKeyPath<TopSwitchSettings, ModifierKeyMask>,
        config: WritableKeyPath<RecognizerConfig, ModifierKeyMask>
    )

    private static let configBoolBindings: [BoolDescriptor] = [
        (Keys.invertWheelVertical, \.invertWheelVertical, \.invertWheelVertical),
        (Keys.invertWheelHorizontal, \.invertWheelHorizontal, \.invertWheelHorizontal),
        (Keys.invertSwipeVertical, \.invertSwipeVertical, \.invertSwipeVertical),
        (Keys.invertSwipeHorizontal, \.invertSwipeHorizontal, \.invertSwipeHorizontal),
        (Keys.invertAppSwitchWheelVertical, \.invertAppSwitchWheelVertical, \.invertAppSwitchWheelVertical),
        (Keys.invertAppSwitchWheelHorizontal, \.invertAppSwitchWheelHorizontal, \.invertAppSwitchWheelHorizontal),
        (Keys.invertAppSwitchSwipeVertical, \.invertAppSwitchSwipeVertical, \.invertAppSwitchSwipeVertical),
        (Keys.invertAppSwitchSwipeHorizontal, \.invertAppSwitchSwipeHorizontal, \.invertAppSwitchSwipeHorizontal),
        (Keys.consumeScrollEvent, \.consumeScrollEvent, \.consumeScrollEvent)
    ]

    private static let configModifierBindings: [ModifierDescriptor] = [
        (Keys.spaceSwitchModifierRaw, \.spaceSwitchModifier, \.spaceSwitchModifier),
        (Keys.appSwitchModifierRaw, \.appSwitchModifier, \.appSwitchModifier),
        (Keys.scrollBypassModifierRaw, \.scrollBypassModifier, \.scrollBypassModifier)
    ]

    private let defaults: UserDefaults
    private let snapshotLock: OSAllocatedUnfairLock<RecognizerConfig>
    private var defersSnapshot = false
    private var forcesPersistence = false

    /// 是否启用 TopSwitch 总开关
    @Published public var isEnabled: Bool {
        willSet {
            guard newValue != isEnabled else { return }
            // Combine 会在属性写入前同步通知订阅者，启动监听时必须能读取到新的开关值。
            snapshotLock.withLock { $0.isEnabled = newValue }
        }
        didSet {
            persist(isEnabled, oldValue: oldValue, key: Keys.isEnabled, syncsConfig: false)
        }
    }

    /// 鼠标垂直滚轮切桌面方向反转
    @Published public var invertWheelVertical: Bool {
        didSet {
            persistDesktopDirection(
                invertWheelVertical,
                oldValue: oldValue,
                key: Keys.invertWheelVertical,
                pairedAppKey: Keys.invertAppSwitchWheelVertical,
                pairedAppValue: invertAppSwitchWheelVertical
            )
        }
    }

    /// 鼠标水平滚轮切桌面方向反转
    @Published public var invertWheelHorizontal: Bool {
        didSet {
            persistDesktopDirection(
                invertWheelHorizontal,
                oldValue: oldValue,
                key: Keys.invertWheelHorizontal,
                pairedAppKey: Keys.invertAppSwitchWheelHorizontal,
                pairedAppValue: invertAppSwitchWheelHorizontal
            )
        }
    }

    /// 触控板垂直滑动切桌面方向反转
    @Published public var invertSwipeVertical: Bool {
        didSet {
            persistDesktopDirection(
                invertSwipeVertical,
                oldValue: oldValue,
                key: Keys.invertSwipeVertical,
                pairedAppKey: Keys.invertAppSwitchSwipeVertical,
                pairedAppValue: invertAppSwitchSwipeVertical
            )
        }
    }

    /// 触控板水平滑动切桌面方向反转
    @Published public var invertSwipeHorizontal: Bool {
        didSet {
            persistDesktopDirection(
                invertSwipeHorizontal,
                oldValue: oldValue,
                key: Keys.invertSwipeHorizontal,
                pairedAppKey: Keys.invertAppSwitchSwipeHorizontal,
                pairedAppValue: invertAppSwitchSwipeHorizontal
            )
        }
    }

    /// 鼠标垂直滚轮切应用方向反转
    @Published public var invertAppSwitchWheelVertical: Bool {
        didSet {
            persist(invertAppSwitchWheelVertical, oldValue: oldValue, key: Keys.invertAppSwitchWheelVertical)
        }
    }

    /// 鼠标水平滚轮切应用方向反转
    @Published public var invertAppSwitchWheelHorizontal: Bool {
        didSet {
            persist(invertAppSwitchWheelHorizontal, oldValue: oldValue, key: Keys.invertAppSwitchWheelHorizontal)
        }
    }

    /// 触控板垂直滑动切应用方向反转
    @Published public var invertAppSwitchSwipeVertical: Bool {
        didSet {
            persist(invertAppSwitchSwipeVertical, oldValue: oldValue, key: Keys.invertAppSwitchSwipeVertical)
        }
    }

    /// 触控板水平滑动切应用方向反转
    @Published public var invertAppSwitchSwipeHorizontal: Bool {
        didSet {
            persist(invertAppSwitchSwipeHorizontal, oldValue: oldValue, key: Keys.invertAppSwitchSwipeHorizontal)
        }
    }

    /// 鼠标滚轮切桌面冷却间隔（秒）
    @Published public var wheelCooldownSeconds: TimeInterval {
        didSet {
            let clamped = RecognizerConfig.normalizedCooldown(wheelCooldownSeconds)
            if clamped != wheelCooldownSeconds {
                wheelCooldownSeconds = clamped
                return
            }
            persist(wheelCooldownSeconds, oldValue: oldValue, key: Keys.wheelCooldownSeconds)
        }
    }

    /// 触控板滑动触发距离阈值（pt）
    @Published public var swipeThresholdPt: Double {
        didSet {
            let clamped = RecognizerConfig.normalizedThreshold(swipeThresholdPt)
            if clamped != swipeThresholdPt {
                swipeThresholdPt = clamped
                return
            }
            persist(swipeThresholdPt, oldValue: oldValue, key: Keys.swipeThresholdPt)
        }
    }

    /// 切桌面时是否拦截原始滚动事件
    @Published public var consumeScrollEvent: Bool {
        didSet {
            persist(consumeScrollEvent, oldValue: oldValue, key: Keys.consumeScrollEvent)
        }
    }

    /// 是否隐藏菜单栏状态图标
    @Published public var hideStatusBarIcon: Bool {
        didSet {
            persist(hideStatusBarIcon, oldValue: oldValue, key: Keys.hideStatusBarIcon, syncsConfig: false)
        }
    }

    /// 是否在程序坞显示图标
    @Published public var showInDock: Bool {
        didSet {
            persist(showInDock, oldValue: oldValue, key: Keys.showInDock, syncsConfig: false)
        }
    }

    /// 界面语言设置（`"system"` 或规范化 BCP-47 语言代码）
    @Published public var appLanguage: String {
        didSet {
            let normalized = L10n.normalizedAppLanguageSetting(appLanguage)
            if normalized != appLanguage {
                appLanguage = normalized
                return
            }
            persist(appLanguage, oldValue: oldValue, key: Keys.appLanguage, syncsConfig: false)
        }
    }

    /// 是否启用全局打开设置快捷键
    @Published public var enableSettingsHotKey: Bool {
        didSet {
            persist(enableSettingsHotKey, oldValue: oldValue, key: Keys.enableSettingsHotKey, syncsConfig: false)
        }
    }

    /// 启用桌面切换时的阻塞冲突检查结果
    public var spaceActivationConflict: ShortcutConflictResult? {
        let result = ShortcutConflictDetector.validateSpaceSwitchModifier(
            spaceSwitchModifier,
            appSwitchModifier: appSwitchModifier,
            appSwitchEnabled: enableAppSwitching,
            bypassModifier: scrollBypassModifier
        )
        return result.severity == .blocking ? result : nil
    }

    /// 启用应用切换时的阻塞冲突检查结果
    public var appActivationConflict: ShortcutConflictResult? {
        let result = ShortcutConflictDetector.validateAppSwitchModifier(
            appSwitchModifier,
            spaceSwitchModifier: spaceSwitchModifier,
            spaceSwitchEnabled: enableSpaceSwitching,
            bypassModifier: scrollBypassModifier
        )
        return result.severity == .blocking ? result : nil
    }

    /// 是否启用桌面切换
    @Published public var enableSpaceSwitching: Bool {
        willSet {
            if !newValue && enableSpaceSwitching {
                snapshotLock.withLock { $0.enableSpaceSwitching = false }
            }
        }
        didSet {
            guard forcesPersistence || enableSpaceSwitching != oldValue else { return }
            if !oldValue && enableSpaceSwitching && spaceActivationConflict != nil {
                enableSpaceSwitching = false
                return
            }
            defaults.set(enableSpaceSwitching, forKey: Keys.enableSpaceSwitching)
            syncSnapshot()
        }
    }

    /// 是否启用应用切换
    @Published public var enableAppSwitching: Bool {
        willSet {
            if !newValue && enableAppSwitching {
                snapshotLock.withLock { $0.enableAppSwitching = false }
            }
        }
        didSet {
            guard forcesPersistence || enableAppSwitching != oldValue else { return }
            if !oldValue && enableAppSwitching && appActivationConflict != nil {
                enableAppSwitching = false
                return
            }
            defaults.set(enableAppSwitching, forKey: Keys.enableAppSwitching)
            syncSnapshot()
        }
    }

    /// 桌面切换触发修饰键
    @Published public var spaceSwitchModifier: ModifierKeyMask {
        didSet {
            persistModifier(spaceSwitchModifier, oldValue: oldValue, key: Keys.spaceSwitchModifierRaw)
        }
    }

    /// 应用切换触发修饰键
    @Published public var appSwitchModifier: ModifierKeyMask {
        didSet {
            persistModifier(appSwitchModifier, oldValue: oldValue, key: Keys.appSwitchModifierRaw)
        }
    }

    /// 临时跳过菜单栏切换的修饰键
    @Published public var scrollBypassModifier: ModifierKeyMask {
        didSet {
            persistModifier(scrollBypassModifier, oldValue: oldValue, key: Keys.scrollBypassModifierRaw)
        }
    }

    /// 取消应用切换的按键虚拟键码
    @Published public var appSwitchCancelKeyCode: UInt32? {
        didSet {
            guard forcesPersistence || appSwitchCancelKeyCode != oldValue else { return }
            if let code = appSwitchCancelKeyCode {
                defaults.set(Int(code), forKey: Keys.appSwitchCancelKeyCode)
            } else {
                defaults.set(-1, forKey: Keys.appSwitchCancelKeyCode)
            }
            syncSnapshot()
        }
    }

    /// 全局打开设置窗口的组合快捷键
    @Published public var settingsHotKey: KeyCombo? {
        didSet {
            guard forcesPersistence || settingsHotKey != oldValue else { return }
            if let combo = settingsHotKey {
                defaults.set(Int(combo.keyCode), forKey: Keys.settingsHotKeyKeyCode)
                defaults.set(Int(combo.modifiers.rawValue), forKey: Keys.settingsHotKeyModifiersRaw)
            } else {
                defaults.set(-1, forKey: Keys.settingsHotKeyKeyCode)
                defaults.set(0, forKey: Keys.settingsHotKeyModifiersRaw)
            }
        }
    }

    /// 从指定 `UserDefaults` 只读加载全部偏好设置（不产生磁盘写入或全局状态副作用）
    public init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults

        let defaultsConfig = RecognizerConfig()
        let legacyWheel = Self.readBool(Keys.legacyInvertWheelDirection, from: userDefaults, default: false)
        let legacySwipe = Self.readBool(Keys.legacyInvertSwipeDirection, from: userDefaults, default: false)

        let initialInvertWheelVertical = Self.readBool(
            Keys.invertWheelVertical, from: userDefaults, default: legacyWheel
        )
        let initialInvertWheelHorizontal = Self.readBool(
            Keys.invertWheelHorizontal, from: userDefaults, default: legacyWheel
        )
        let initialInvertSwipeVertical = Self.readBool(
            Keys.invertSwipeVertical, from: userDefaults, default: legacySwipe
        )
        let initialInvertSwipeHorizontal = Self.readBool(
            Keys.invertSwipeHorizontal, from: userDefaults, default: legacySwipe
        )

        let initialCancelKeyCode = Self.readCancelKeyCode(
            from: userDefaults, fallback: defaultsConfig.appSwitchCancelKeyCode
        )
        let initialSettingsHotKey = Self.readSettingsHotKey(from: userDefaults)

        let initialConfig = RecognizerConfig(
            isEnabled: Self.readBool(Keys.isEnabled, from: userDefaults, default: defaultsConfig.isEnabled),
            invertWheelVertical: initialInvertWheelVertical,
            invertWheelHorizontal: initialInvertWheelHorizontal,
            invertSwipeVertical: initialInvertSwipeVertical,
            invertSwipeHorizontal: initialInvertSwipeHorizontal,
            invertAppSwitchWheelVertical: Self.readBool(
                Keys.invertAppSwitchWheelVertical, from: userDefaults, default: initialInvertWheelVertical
            ),
            invertAppSwitchWheelHorizontal: Self.readBool(
                Keys.invertAppSwitchWheelHorizontal, from: userDefaults, default: initialInvertWheelHorizontal
            ),
            invertAppSwitchSwipeVertical: Self.readBool(
                Keys.invertAppSwitchSwipeVertical, from: userDefaults, default: initialInvertSwipeVertical
            ),
            invertAppSwitchSwipeHorizontal: Self.readBool(
                Keys.invertAppSwitchSwipeHorizontal, from: userDefaults, default: initialInvertSwipeHorizontal
            ),
            wheelCooldownSeconds: Self.readDouble(
                Keys.wheelCooldownSeconds, from: userDefaults, default: defaultsConfig.wheelCooldownSeconds
            ),
            swipeThresholdPt: Self.readDouble(
                Keys.swipeThresholdPt, from: userDefaults, default: defaultsConfig.swipeThresholdPt
            ),
            consumeScrollEvent: Self.readBool(
                Keys.consumeScrollEvent, from: userDefaults, default: defaultsConfig.consumeScrollEvent
            ),
            enableSpaceSwitching: Self.readBool(
                Keys.enableSpaceSwitching, from: userDefaults, default: defaultsConfig.enableSpaceSwitching
            ),
            enableAppSwitching: Self.readBool(
                Keys.enableAppSwitching, from: userDefaults, default: defaultsConfig.enableAppSwitching
            ),
            spaceSwitchModifier: Self.readModifier(
                Keys.spaceSwitchModifierRaw, from: userDefaults, default: defaultsConfig.spaceSwitchModifier
            ),
            appSwitchModifier: Self.readModifier(
                Keys.appSwitchModifierRaw, from: userDefaults, default: defaultsConfig.appSwitchModifier
            ),
            scrollBypassModifier: Self.readModifier(
                Keys.scrollBypassModifierRaw, from: userDefaults, default: defaultsConfig.scrollBypassModifier
            ),
            appSwitchCancelKeyCode: initialCancelKeyCode
        )

        self.snapshotLock = OSAllocatedUnfairLock(initialState: initialConfig)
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
        self.hideStatusBarIcon = Self.readBool(Keys.hideStatusBarIcon, from: userDefaults, default: false)
        self.showInDock = Self.readBool(Keys.showInDock, from: userDefaults, default: false)
        self.appLanguage = L10n.normalizedAppLanguageSetting(userDefaults.string(forKey: Keys.appLanguage))
        self.enableSettingsHotKey = Self.readBool(Keys.enableSettingsHotKey, from: userDefaults, default: true)
        self.enableSpaceSwitching = initialConfig.enableSpaceSwitching
        self.enableAppSwitching = initialConfig.enableAppSwitching
        self.spaceSwitchModifier = initialConfig.spaceSwitchModifier
        self.appSwitchModifier = initialConfig.appSwitchModifier
        self.scrollBypassModifier = initialConfig.scrollBypassModifier
        // 直接初始化包装器，避免读取异常旧键位时触发 didSet 覆盖磁盘记录。
        self._appSwitchCancelKeyCode = Published(initialValue: initialConfig.appSwitchCancelKeyCode)
        self._settingsHotKey = Published(initialValue: initialSettingsHotKey)
    }

    /// 显式将当前 `appLanguage` 偏好同步到全局 `L10n.preferredLanguageOverride`
    public func applyLanguagePreference() {
        Self.applyLanguagePreference(appLanguage)
    }

    /// 将指定语言代码同步到全局 `L10n.preferredLanguageOverride`
    public static func applyLanguagePreference(_ language: String) {
        let normalized = L10n.normalizedAppLanguageSetting(language)
        L10n.preferredLanguageOverride = (normalized == L10n.systemLanguageOption) ? nil : normalized
    }

    /// 线程安全获取当前配置快照（`OSAllocatedUnfairLock`，零 ObjC 分发）
    public nonisolated func configSnapshot() -> RecognizerConfig {
        snapshotLock.withLock { $0 }
    }

    /// 将全部偏好、方向与快捷键恢复为出厂默认值
    public func resetToDefaults() {
        let defaultsConfig = RecognizerConfig()
        let wasForced = forcesPersistence
        forcesPersistence = true
        defer { forcesPersistence = wasForced }
        batchSnapshotUpdate {
            for binding in Self.configBoolBindings {
                self[keyPath: binding.settings] = defaultsConfig[keyPath: binding.config]
            }
            wheelCooldownSeconds = defaultsConfig.wheelCooldownSeconds
            swipeThresholdPt = defaultsConfig.swipeThresholdPt
            resetShortcutsToDefaults()
            enableSpaceSwitching = defaultsConfig.enableSpaceSwitching
            enableAppSwitching = defaultsConfig.enableAppSwitching
        }
        defaults.removeObject(forKey: Keys.legacyInvertWheelDirection)
        defaults.removeObject(forKey: Keys.legacyInvertSwipeDirection)
        defaults.removeObject(forKey: Keys.legacyBypassWithOptionKey)
        hideStatusBarIcon = false
        showInDock = false
        appLanguage = L10n.systemLanguageOption
        isEnabled = defaultsConfig.isEnabled
    }

    /// 仅重置所有快捷键与修饰键配置
    public func resetShortcutsToDefaults() {
        let defaultsConfig = RecognizerConfig()
        let wasForced = forcesPersistence
        forcesPersistence = true
        defer { forcesPersistence = wasForced }
        batchSnapshotUpdate {
            for binding in Self.configModifierBindings {
                self[keyPath: binding.settings] = defaultsConfig[keyPath: binding.config]
            }
            appSwitchCancelKeyCode = RecognizerConfig.defaultAppSwitchCancelKeyCode
            settingsHotKey = .defaultSettingsHotKey
            enableSettingsHotKey = true
        }
    }

    /// 一键互换「桌面切换」与「应用切换」的触发修饰键
    public func swapSpaceAndAppModifiers() {
        // 交换途中两者会短暂相同，给事件回调只发布最终组合。
        batchSnapshotUpdate {
            (spaceSwitchModifier, appSwitchModifier) = (appSwitchModifier, spaceSwitchModifier)
        }
    }

    // MARK: - Private Helpers

    private func persist<T: Equatable>(
        _ newValue: T,
        oldValue: T,
        key: String,
        syncsConfig: Bool = true
    ) {
        guard forcesPersistence || newValue != oldValue else { return }
        defaults.set(newValue, forKey: key)
        if syncsConfig {
            syncSnapshot()
        }
    }

    private func persistDesktopDirection(
        _ newValue: Bool,
        oldValue: Bool,
        key: String,
        pairedAppKey: String,
        pairedAppValue: Bool
    ) {
        guard forcesPersistence || newValue != oldValue else { return }
        // 若旧版升级后尚未持久化对应应用轴，先锁定已继承值，确保修改桌面方向不回溯改变应用方向。
        if !forcesPersistence && defaults.object(forKey: pairedAppKey) == nil {
            defaults.set(pairedAppValue, forKey: pairedAppKey)
        }
        defaults.set(newValue, forKey: key)
        syncSnapshot()
    }

    private func persistModifier(_ newValue: ModifierKeyMask, oldValue: ModifierKeyMask, key: String) {
        guard forcesPersistence || newValue != oldValue else { return }
        defaults.set(Int(newValue.rawValue), forKey: key)
        syncSnapshot()
    }

    private func batchSnapshotUpdate(_ updates: () -> Void) {
        let wasDeferred = defersSnapshot
        defersSnapshot = true
        updates()
        defersSnapshot = wasDeferred
        if !wasDeferred {
            syncSnapshot()
        }
    }

    private func syncSnapshot() {
        guard !defersSnapshot else { return }
        var next = RecognizerConfig(
            isEnabled: isEnabled,
            wheelCooldownSeconds: wheelCooldownSeconds,
            swipeThresholdPt: swipeThresholdPt,
            enableSpaceSwitching: enableSpaceSwitching,
            enableAppSwitching: enableAppSwitching,
            appSwitchCancelKeyCode: appSwitchCancelKeyCode
        )
        for binding in Self.configBoolBindings {
            next[keyPath: binding.config] = self[keyPath: binding.settings]
        }
        for binding in Self.configModifierBindings {
            next[keyPath: binding.config] = self[keyPath: binding.settings]
        }
        let snapshot = next
        snapshotLock.withLock { $0 = snapshot }
    }

    private static func readBool(_ key: String, from defaults: UserDefaults, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }

    private static func readDouble(_ key: String, from defaults: UserDefaults, default fallback: Double) -> Double {
        defaults.object(forKey: key) as? Double ?? fallback
    }

    private static func readModifier(
        _ key: String,
        from defaults: UserDefaults,
        default fallback: ModifierKeyMask
    ) -> ModifierKeyMask {
        guard let raw = defaults.object(forKey: key) as? Int else { return fallback }
        return ModifierKeyMask(rawValue: UInt32(bitPattern: Int32(truncatingIfNeeded: raw)))
    }

    private static func readCancelKeyCode(from defaults: UserDefaults, fallback: UInt32?) -> UInt32? {
        guard let raw = defaults.object(forKey: Keys.appSwitchCancelKeyCode) as? Int else {
            return fallback
        }
        if raw < 0 { return nil }
        if let key = UInt16(exactly: raw),
            ShortcutConflictDetector.validateCancelKeyCode(UInt32(key)).severity != .blocking
        {
            return UInt32(key)
        }
        return fallback
    }

    private static func readSettingsHotKey(from defaults: UserDefaults) -> KeyCombo? {
        guard let codeRaw = defaults.object(forKey: Keys.settingsHotKeyKeyCode) as? Int else {
            return .defaultSettingsHotKey
        }
        guard let key = UInt16(exactly: codeRaw) else { return nil }
        let mods = readModifier(Keys.settingsHotKeyModifiersRaw, from: defaults, default: [])
        let combo = KeyCombo(keyCode: UInt32(key), modifiers: mods)
        // 旧配置或缺失的修饰键也必须遵守录制限制，避免全局占用普通打字键。
        let validation = ShortcutConflictDetector.validateGlobalSettingsHotKey(combo, systemHotKeys: [])
        return validation.severity == .blocking ? nil : combo
    }
}
