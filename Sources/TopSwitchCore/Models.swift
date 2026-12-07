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
    public var invertWheelVertical: Bool
    public var invertWheelHorizontal: Bool
    public var invertSwipeVertical: Bool
    public var invertSwipeHorizontal: Bool
    public var wheelCooldownSeconds: TimeInterval
    public var swipeThresholdPt: Double
    public var consumeScrollEvent: Bool
    public var bypassWithOptionKey: Bool
    public var optionScrollSwitchesApps: Bool

    public static let defaultWheelCooldownSeconds: TimeInterval = 0.25
    public static let wheelCooldownRange: ClosedRange<TimeInterval> = 0.10...0.60
    public static let defaultSwipeThresholdPt: Double = 22.0
    public static let swipeThresholdRange: ClosedRange<Double> = 8.0...60.0

    public init(
        isEnabled: Bool = true,
        invertWheelVertical: Bool = false,
        invertWheelHorizontal: Bool = false,
        invertSwipeVertical: Bool = false,
        invertSwipeHorizontal: Bool = false,
        wheelCooldownSeconds: TimeInterval = RecognizerConfig.defaultWheelCooldownSeconds,
        swipeThresholdPt: Double = RecognizerConfig.defaultSwipeThresholdPt,
        consumeScrollEvent: Bool = true,
        bypassWithOptionKey: Bool = true,
        optionScrollSwitchesApps: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.invertWheelVertical = invertWheelVertical
        self.invertWheelHorizontal = invertWheelHorizontal
        self.invertSwipeVertical = invertSwipeVertical
        self.invertSwipeHorizontal = invertSwipeHorizontal
        self.wheelCooldownSeconds = Self.clamp(wheelCooldownSeconds, to: Self.wheelCooldownRange)
        self.swipeThresholdPt = Self.clamp(swipeThresholdPt, to: Self.swipeThresholdRange)
        self.consumeScrollEvent = consumeScrollEvent
        self.bypassWithOptionKey = bypassWithOptionKey
        self.optionScrollSwitchesApps = optionScrollSwitchesApps
    }

    private static func clamp<T: Comparable>(_ value: T, to range: ClosedRange<T>) -> T {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// 持久化设置与线程安全快照容器
public final class TopSwitchSettings: ObservableObject {
    private enum Keys {
        static let isEnabled = "topswitch.isEnabled"
        static let legacyInvertWheelDirection = "topswitch.invertWheelDirection"
        static let legacyInvertSwipeDirection = "topswitch.invertSwipeDirection"
        static let invertWheelVertical = "topswitch.invertWheelVertical"
        static let invertWheelHorizontal = "topswitch.invertWheelHorizontal"
        static let invertSwipeVertical = "topswitch.invertSwipeVertical"
        static let invertSwipeHorizontal = "topswitch.invertSwipeHorizontal"
        static let wheelCooldownSeconds = "topswitch.wheelCooldownSeconds"
        static let swipeThresholdPt = "topswitch.swipeThresholdPt"
        static let consumeScrollEvent = "topswitch.consumeScrollEvent"
        static let bypassWithOptionKey = "topswitch.bypassWithOptionKey"
        static let hideStatusBarIcon = "topswitch.hideStatusBarIcon"
        static let showInDock = "topswitch.showInDock"
        static let enableSettingsHotKey = "topswitch.enableSettingsHotKey"
        static let optionScrollSwitchesApps = "topswitch.optionScrollSwitchesApps"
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

    @Published public var showInDock: Bool {
        didSet {
            defaults.set(showInDock, forKey: Keys.showInDock)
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

    public init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults

        let initialEnabled = userDefaults.object(forKey: Keys.isEnabled) as? Bool ?? true
        let legacyWheel = userDefaults.object(forKey: Keys.legacyInvertWheelDirection) as? Bool ?? false
        let legacySwipe = userDefaults.object(forKey: Keys.legacyInvertSwipeDirection) as? Bool ?? false
        let initialInvertWheelVertical = userDefaults.object(forKey: Keys.invertWheelVertical) as? Bool ?? legacyWheel
        let initialInvertWheelHorizontal = userDefaults.object(forKey: Keys.invertWheelHorizontal) as? Bool ?? legacyWheel
        let initialInvertSwipeVertical = userDefaults.object(forKey: Keys.invertSwipeVertical) as? Bool ?? legacySwipe
        let initialInvertSwipeHorizontal = userDefaults.object(forKey: Keys.invertSwipeHorizontal) as? Bool ?? legacySwipe
        let initialCooldown = userDefaults.object(forKey: Keys.wheelCooldownSeconds) as? Double ?? RecognizerConfig.defaultWheelCooldownSeconds
        let initialThreshold = userDefaults.object(forKey: Keys.swipeThresholdPt) as? Double ?? RecognizerConfig.defaultSwipeThresholdPt
        let initialConsume = userDefaults.object(forKey: Keys.consumeScrollEvent) as? Bool ?? true
        let initialBypassOption = userDefaults.object(forKey: Keys.bypassWithOptionKey) as? Bool ?? true
        let initialHideStatusBarIcon = userDefaults.object(forKey: Keys.hideStatusBarIcon) as? Bool ?? false
        let initialShowInDock = userDefaults.object(forKey: Keys.showInDock) as? Bool ?? false
        let initialEnableSettingsHotKey = userDefaults.object(forKey: Keys.enableSettingsHotKey) as? Bool ?? true
        let initialOptionScrollApps = userDefaults.object(forKey: Keys.optionScrollSwitchesApps) as? Bool ?? true

        let initialConfig = RecognizerConfig(
            isEnabled: initialEnabled,
            invertWheelVertical: initialInvertWheelVertical,
            invertWheelHorizontal: initialInvertWheelHorizontal,
            invertSwipeVertical: initialInvertSwipeVertical,
            invertSwipeHorizontal: initialInvertSwipeHorizontal,
            wheelCooldownSeconds: initialCooldown,
            swipeThresholdPt: initialThreshold,
            consumeScrollEvent: initialConsume,
            bypassWithOptionKey: initialBypassOption,
            optionScrollSwitchesApps: initialOptionScrollApps
        )

        self.cachedConfig = initialConfig
        self.isEnabled = initialConfig.isEnabled
        self.invertWheelVertical = initialConfig.invertWheelVertical
        self.invertWheelHorizontal = initialConfig.invertWheelHorizontal
        self.invertSwipeVertical = initialConfig.invertSwipeVertical
        self.invertSwipeHorizontal = initialConfig.invertSwipeHorizontal
        self.wheelCooldownSeconds = initialConfig.wheelCooldownSeconds
        self.swipeThresholdPt = initialConfig.swipeThresholdPt
        self.consumeScrollEvent = initialConfig.consumeScrollEvent
        self.bypassWithOptionKey = initialConfig.bypassWithOptionKey
        self.hideStatusBarIcon = initialHideStatusBarIcon
        self.showInDock = initialShowInDock
        self.enableSettingsHotKey = initialEnableSettingsHotKey
        self.optionScrollSwitchesApps = initialConfig.optionScrollSwitchesApps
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
        invertWheelVertical = defaultsConfig.invertWheelVertical
        invertWheelHorizontal = defaultsConfig.invertWheelHorizontal
        invertSwipeVertical = defaultsConfig.invertSwipeVertical
        invertSwipeHorizontal = defaultsConfig.invertSwipeHorizontal
        wheelCooldownSeconds = defaultsConfig.wheelCooldownSeconds
        swipeThresholdPt = defaultsConfig.swipeThresholdPt
        consumeScrollEvent = defaultsConfig.consumeScrollEvent
        bypassWithOptionKey = defaultsConfig.bypassWithOptionKey
        optionScrollSwitchesApps = defaultsConfig.optionScrollSwitchesApps
        hideStatusBarIcon = false
        showInDock = false
        enableSettingsHotKey = true
    }

    private func syncSnapshot() {
        let next = RecognizerConfig(
            isEnabled: isEnabled,
            invertWheelVertical: invertWheelVertical,
            invertWheelHorizontal: invertWheelHorizontal,
            invertSwipeVertical: invertSwipeVertical,
            invertSwipeHorizontal: invertSwipeHorizontal,
            wheelCooldownSeconds: wheelCooldownSeconds,
            swipeThresholdPt: swipeThresholdPt,
            consumeScrollEvent: consumeScrollEvent,
            bypassWithOptionKey: bypassWithOptionKey,
            optionScrollSwitchesApps: optionScrollSwitchesApps
        )
        snapshotLock.lock()
        cachedConfig = next
        snapshotLock.unlock()
    }
}
