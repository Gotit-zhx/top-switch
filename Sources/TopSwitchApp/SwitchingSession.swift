import AppKit
import Combine
import TopSwitchCore

/// 安全封装主线程 Timer，确保 `@MainActor` 类析构时零并发告警且必定失效。
private final class MainRunLoopTimerBox: @unchecked Sendable {
    var timer: Timer?

    deinit {
        timer?.invalidate()
    }

    func replace(with newTimer: Timer?) {
        timer?.invalidate()
        timer = newTimer
    }
}

/// 用户的总开关、限时暂停、前台例外和系统挂起相互独立。解除任何一项都不能覆盖另一项。
@MainActor
final class SwitchingSession: ObservableObject {
    enum Suspension: Hashable {
        case sleep
        case display
        case inactiveUser
        case locked
    }

    static let durations = [5, 15, 30, 60]
    private static let deadlineKey = "topswitch.pauseUntil"

    let exclusions: AppExclusions
    private let defaults: UserDefaults
    private let clock: () -> Date
    private var observation: AnyCancellable?
    private let timerBox = MainRunLoopTimerBox()
    private var suspended = Set<Suspension>()
    var onChange: (() -> Void)?

    @Published private var exclusion: AppExclusions.Exclusion?
    var excludedAppName: String? { exclusion?.name }
    @Published private(set) var pauseUntil: Date?

    var systemSuspended: Bool { !suspended.isEmpty }
    var isHeld: Bool { systemSuspended || exclusion != nil || pauseUntil != nil }

    init(defaults: UserDefaults = .standard, clock: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.clock = clock
        self.exclusions = AppExclusions(defaults: defaults)
        observation = exclusions.$exclusion.sink { [weak self] reason in
            guard let self, self.exclusion != reason else { return }
            self.exclusion = reason
            self.onChange?()
        }
        if let saved = defaults.object(forKey: Self.deadlineKey) as? Date {
            let interval = saved.timeIntervalSince(clock())
            if interval > 0 && interval <= 3600 {
                pauseUntil = saved
                scheduleResume()
            } else {
                defaults.removeObject(forKey: Self.deadlineKey)
            }
        }
    }

    func pause(minutes: Int) {
        guard Self.durations.contains(minutes) else { return }
        pauseUntil = clock().addingTimeInterval(TimeInterval(minutes * 60))
        defaults.set(pauseUntil, forKey: Self.deadlineKey)
        scheduleResume()
        onChange?()
    }

    func resume() {
        guard pauseUntil != nil else { return }
        timerBox.replace(with: nil)
        pauseUntil = nil
        defaults.removeObject(forKey: Self.deadlineKey)
        onChange?()
    }

    /// Timer 在系统休眠期间可能错过触发点，唤醒和系统时钟变化时再核对截止时间。
    func recheckDeadline() {
        guard let pauseUntil else { return }
        let remaining = pauseUntil.timeIntervalSince(clock())
        if remaining <= 0 || remaining > 3600 {
            resume()
        } else {
            scheduleResume()
        }
    }

    func isLastSuspension(_ reason: Suspension) -> Bool {
        suspended.count == 1 && suspended.contains(reason)
    }

    func setSuspended(_ reason: Suspension, _ enabled: Bool) {
        let before = systemSuspended
        if enabled {
            suspended.insert(reason)
        } else {
            suspended.remove(reason)
        }
        if before != systemSuspended { onChange?() }
    }

    func shouldListen(trusted: Bool, config: RecognizerConfig) -> Bool {
        pauseUntil == nil && canResume(trusted: trusted, config: config)
    }

    func canResume(trusted: Bool, config: RecognizerConfig) -> Bool {
        trusted && config.isEnabled && (config.enableSpaceSwitching || config.enableAppSwitching)
            && !systemSuspended && exclusion == nil
    }

    func pauseLabels(trusted: Bool, config: RecognizerConfig) -> (deadline: String, action: String)? {
        guard let pauseUntil else { return nil }
        let ready = canResume(trusted: trusted, config: config)
        let time = pauseUntil.formatted(date: .omitted, time: .shortened)
        return (
            L10n.format(ready ? "pause.until" : "pause.ends", time),
            L10n.string(ready ? "pause.resume" : "pause.end_timer")
        )
    }

    private func scheduleResume() {
        timerBox.replace(with: nil)
        guard let pauseUntil else { return }
        let remaining = max(0.05, pauseUntil.timeIntervalSince(clock()))
        let wake = Timer(timeInterval: remaining, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.recheckDeadline()
            }
        }
        RunLoop.main.add(wake, forMode: .common)
        timerBox.replace(with: wake)
    }
}
