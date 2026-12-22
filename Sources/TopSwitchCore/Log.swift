import os

/// TopSwitch 统一结构化日志入口（严禁在 EventTap 滚轮热路径中调用）
package enum TopSwitchLog {
    private static let subsystem = "com.topswitch.app"

    package static let tap = Logger(subsystem: subsystem, category: "tap")
    package static let skylight = Logger(subsystem: subsystem, category: "skylight")
    package static let switcher = Logger(subsystem: subsystem, category: "switcher")
    package static let lifecycle = Logger(subsystem: subsystem, category: "lifecycle")
    package static let settings = Logger(subsystem: subsystem, category: "settings")
    package static let l10n = Logger(subsystem: subsystem, category: "l10n")
}
