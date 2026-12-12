import AppKit
import Foundation

// The runner is disposable. Never open an additional product instance on a developer's Mac.
guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
      ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
      CommandLine.arguments.count == 2,
      NSRunningApplication.runningApplications(withBundleIdentifier: "com.topswitch.app").isEmpty else {
    exit(2)
}

func eventually(_ description: String, timeout: TimeInterval = 15, check: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !check() {
        guard Date() < deadline else {
            throw NSError(domain: "TopSwitch.FirstLaunch", code: 1, userInfo: [NSLocalizedDescriptionKey: description])
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    }
    print("PASS", description)
}

func launch(_ args: [String]) throws -> Process {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
    task.arguments = args
    try task.run()
    return task
}

// Use only window bounds and the test process ID. No screenshot or Accessibility access.
func hasWindow(_ task: Process, minimumWidth: CGFloat) -> Bool {
    guard task.isRunning,
          let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return false }
    return list.contains { item in
        guard item[kCGWindowOwnerPID as String] as? Int32 == task.processIdentifier,
              let bounds = item[kCGWindowBounds as String] as? [String: Any],
              let width = bounds["Width"] as? CGFloat, let height = bounds["Height"] as? CGFloat else { return false }
        return width >= minimumWidth && height > 250
    }
}

func testInstall() throws {
    let first = try launch([])
    defer { if first.isRunning { first.terminate() } }
    try eventually("Fresh launch opens the permission guide") { hasWindow(first, minimumWidth: 400) }
    let reopen = try launch(["--open-settings"])
    defer { if reopen.isRunning { reopen.terminate() } }
    try eventually("Duplicate launch exits cleanly") { !reopen.isRunning && reopen.terminationStatus == 0 }
    try eventually("Original process opens Settings") { hasWindow(first, minimumWidth: 680) }
    first.terminate()
    try eventually("Test process stops") { !first.isRunning }
    let next = try launch(["--open-settings"])
    defer { if next.isRunning { next.terminate() } }
    try eventually("Reopen after quit displays a usable window") { hasWindow(next, minimumWidth: 400) }
}

do { try testInstall() } catch {
    fputs("First launch failed: \(error.localizedDescription)\n", stderr)
    exit(1)
}
