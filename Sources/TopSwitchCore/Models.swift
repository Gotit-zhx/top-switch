import Combine
import Foundation

/// 桌面切换方向
public enum SpaceDirection: String, Equatable, Sendable {
    case left
    case right

    public var displayName: String {
        switch self {
        case .left:
            return "左侧桌面"
        case .right:
            return "右侧桌面"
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

/// Option + 滚动应用切换步进方向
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
    public var invertWheelDirection: Bool
    public var invertSwipeDirection: Bool
    public var wheelCooldownSeconds: TimeInterval
    public var swipeThresholdPt: Double
    public var consumeScrollEvent: Bool
    public var bypassWithOptionKey: Bool
    public var optionScrollSwitchesApps: Bool
    public var invertAppSwitchWheelDirection: Bool
    public var invertAppSwitchSwipeDirection: Bool

    public static let defaultWheelCooldownSeconds: TimeInterval = 0.25
    public static let wheelCooldownRange: ClosedRange<TimeInterval> = 0.10...0.60
    public static let defaultSwipeThresholdPt: Double = 22.0
    public static let swipeThresholdRange: ClosedRange<Double> = 8.0...60.0

    public init(
        isEnabled: Bool = true,
        invertWheelDirection: Bool = false,
        invertSwipeDirection: Bool = false,
        wheelCooldownSeconds: TimeInterval = RecognizerConfig.defaultWheelCooldownSeconds,
        swipeThresholdPt: Double = RecognizerConfig.defaultSwipeThresholdPt,
        consumeScrollEvent: Bool = true,
        bypassWithOptionKey: Bool = true,
        optionScrollSwitchesApps: Bool = true,
        invertAppSwitchWheelDirection: Bool = false,
        invertAppSwitchSwipeDirection: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.invertWheelDirection = invertWheelDirection
        self.invertSwipeDirection = invertSwipeDirection
        self.wheelCooldownSeconds = Self.clamp(wheelCooldownSeconds, to: Self.wheelCooldownRange)
        self.swipeThresholdPt = Self.clamp(swipeThresholdPt, to: Self.swipeThresholdRange)
        self.consumeScrollEvent = consumeScrollEvent
        self.bypassWithOptionKey = bypassWithOptionKey
        self.optionScrollSwitchesApps = optionScrollSwitchesApps
        self.invertAppSwitchWheelDirection = invertAppSwitchWheelDirection
        self.invertAppSwitchSwipeDirection = invertAppSwitchSwipeDirection
    }

    private static func clamp<T: Comparable>(_ value: T, to range: ClosedRange<T>) -> T {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// 持久化设置与线程安全快照容器
public final class TopSwitchSettings: ObservableObject {
    private enum Keys {
        static let isEnabled = "topswitch.isEnabled"
        static let invertWheelDirection = "topswitch.invertWheelDirection"
        static let invertSwipeDirection = "topswitch.invertSwipeDirection"
        static let wheelCooldownSeconds = "topswitch.wheelCooldownSeconds"
        static let swipeThresholdPt = "topswitch.swipeThresholdPt"
        static let consumeScrollEvent = "topswitch.consumeScrollEvent"
        static let bypassWithOptionKey = "topswitch.bypassWithOptionKey"
        static let hideStatusBarIcon = "topswitch.hideStatusBarIcon"
        static let enableSettingsHotKey = "topswitch.enableSettingsHotKey"
        static let optionScrollSwitchesApps = "topswitch.optionScrollSwitchesApps"
        static let legacyInvertAppSwitchDirection = "topswitch.invertAppSwitchDirection"
        static let invertAppSwitchWheelDirection = "topswitch.invertAppSwitchWheelDirection"
        static let invertAppSwitchSwipeDirection = "topswitch.invertAppSwitchSwipeDirection"
    }

    private let defaults: UserDefaults
    private let snapshotLock = NSLock()
    private var cachedConfig: RecognizerConfig

    @Published public var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Keys.isEnabled)
            syncSnapshot()
        }
    }

    @Published public var invertWheelDirection: Bool {
        didSet {
            defaults.set(invertWheelDirection, forKey: Keys.invertWheelDirection)
            syncSnapshot()
        }
    }

    @Published public var invertSwipeDirection: Bool {
        didSet {
            defaults.set(invertSwipeDirection, forKey: Keys.invertSwipeDirection)
            syncSnapshot()
        }
    }

    @Published public var wheelCooldownSeconds: TimeInterval {
        didSet {
            let clamped = min(max(wheelCooldownSeconds, RecognizerConfig.wheelCooldownRange.lowerBound), RecognizerConfig.wheelCooldownRange.upperBound)
            if clamped != wheelCooldownSeconds {
                wheelCooldownSeconds = clamped
                return
            }
            defaults.set(wheelCooldownSeconds, forKey: Keys.wheelCooldownSeconds)
            syncSnapshot()
        }
    }

    @Published public var swipeThresholdPt: Double {
        didSet {
            let clamped = min(max(swipeThresholdPt, RecognizerConfig.swipeThresholdRange.lowerBound), RecognizerConfig.swipeThresholdRange.upperBound)
            if clamped != swipeThresholdPt {
                swipeThresholdPt = clamped
                return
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

    @Published public var enableSettingsHotKey: Bool {
        didSet {
            defaults.set(enableSettingsHotKey, forKey: Keys.enableSettingsHotKey)
        }
    }

    @Published public var optionScrollSwitchesApps: Bool {
        didSet {
            defaults.set(optionScrollSwitchesApps, forKey: Keys.optionScrollSwitchesApps)
            syncSnapshot()
        }
    }

    @Published public var invertAppSwitchWheelDirection: Bool {
        didSet {
            defaults.set(invertAppSwitchWheelDirection, forKey: Keys.invertAppSwitchWheelDirection)
            syncSnapshot()
        }
    }

    @Published public var invertAppSwitchSwipeDirection: Bool {
        didSet {
            defaults.set(invertAppSwitchSwipeDirection, forKey: Keys.invertAppSwitchSwipeDirection)
            syncSnapshot()
        }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults

        let initialEnabled = userDefaults.object(forKey: Keys.isEnabled) as? Bool ?? true
        let initialInvertWheel = userDefaults.object(forKey: Keys.invertWheelDirection) as? Bool ?? false
        let initialInvertSwipe = userDefaults.object(forKey: Keys.invertSwipeDirection) as? Bool ?? false
        let initialCooldown = userDefaults.object(forKey: Keys.wheelCooldownSeconds) as? Double ?? RecognizerConfig.defaultWheelCooldownSeconds
        let initialThreshold = userDefaults.object(forKey: Keys.swipeThresholdPt) as? Double ?? RecognizerConfig.defaultSwipeThresholdPt
        let initialConsume = userDefaults.object(forKey: Keys.consumeScrollEvent) as? Bool ?? true
        let initialBypassOption = userDefaults.object(forKey: Keys.bypassWithOptionKey) as? Bool ?? true
        let initialHideStatusBarIcon = userDefaults.object(forKey: Keys.hideStatusBarIcon) as? Bool ?? false
        let initialEnableSettingsHotKey = userDefaults.object(forKey: Keys.enableSettingsHotKey) as? Bool ?? true
        let initialOptionScrollApps = userDefaults.object(forKey: Keys.optionScrollSwitchesApps) as? Bool ?? true
        let legacyInvertApp = userDefaults.object(forKey: Keys.legacyInvertAppSwitchDirection) as? Bool ?? false
        let initialInvertAppWheel = userDefaults.object(forKey: Keys.invertAppSwitchWheelDirection) as? Bool ?? legacyInvertApp
        let initialInvertAppSwipe = userDefaults.object(forKey: Keys.invertAppSwitchSwipeDirection) as? Bool ?? legacyInvertApp

        let initialConfig = RecognizerConfig(
            isEnabled: initialEnabled,
            invertWheelDirection: initialInvertWheel,
            invertSwipeDirection: initialInvertSwipe,
            wheelCooldownSeconds: initialCooldown,
            swipeThresholdPt: initialThreshold,
            consumeScrollEvent: initialConsume,
            bypassWithOptionKey: initialBypassOption,
            optionScrollSwitchesApps: initialOptionScrollApps,
            invertAppSwitchWheelDirection: initialInvertAppWheel,
            invertAppSwitchSwipeDirection: initialInvertAppSwipe
        )

        self.cachedConfig = initialConfig
        self.isEnabled = initialConfig.isEnabled
        self.invertWheelDirection = initialConfig.invertWheelDirection
        self.invertSwipeDirection = initialConfig.invertSwipeDirection
        self.wheelCooldownSeconds = initialConfig.wheelCooldownSeconds
        self.swipeThresholdPt = initialConfig.swipeThresholdPt
        self.consumeScrollEvent = initialConfig.consumeScrollEvent
        self.bypassWithOptionKey = initialConfig.bypassWithOptionKey
        self.hideStatusBarIcon = initialHideStatusBarIcon
        self.enableSettingsHotKey = initialEnableSettingsHotKey
        self.optionScrollSwitchesApps = initialConfig.optionScrollSwitchesApps
        self.invertAppSwitchWheelDirection = initialConfig.invertAppSwitchWheelDirection
        self.invertAppSwitchSwipeDirection = initialConfig.invertAppSwitchSwipeDirection
    }

    /// 线程安全获取当前配置快照
    public func configSnapshot() -> RecognizerConfig {
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        return cachedConfig
    }

    public func resetToDefaults() {
        let defaultsConfig = RecognizerConfig()
        isEnabled = defaultsConfig.isEnabled
        invertWheelDirection = defaultsConfig.invertWheelDirection
        invertSwipeDirection = defaultsConfig.invertSwipeDirection
        wheelCooldownSeconds = defaultsConfig.wheelCooldownSeconds
        swipeThresholdPt = defaultsConfig.swipeThresholdPt
        consumeScrollEvent = defaultsConfig.consumeScrollEvent
        bypassWithOptionKey = defaultsConfig.bypassWithOptionKey
        optionScrollSwitchesApps = defaultsConfig.optionScrollSwitchesApps
        invertAppSwitchWheelDirection = defaultsConfig.invertAppSwitchWheelDirection
        invertAppSwitchSwipeDirection = defaultsConfig.invertAppSwitchSwipeDirection
        hideStatusBarIcon = false
        enableSettingsHotKey = true
    }

    private func syncSnapshot() {
        let next = RecognizerConfig(
            isEnabled: isEnabled,
            invertWheelDirection: invertWheelDirection,
            invertSwipeDirection: invertSwipeDirection,
            wheelCooldownSeconds: wheelCooldownSeconds,
            swipeThresholdPt: swipeThresholdPt,
            consumeScrollEvent: consumeScrollEvent,
            bypassWithOptionKey: bypassWithOptionKey,
            optionScrollSwitchesApps: optionScrollSwitchesApps,
            invertAppSwitchWheelDirection: invertAppSwitchWheelDirection,
            invertAppSwitchSwipeDirection: invertAppSwitchSwipeDirection
        )
        snapshotLock.lock()
        cachedConfig = next
        snapshotLock.unlock()
    }
}
