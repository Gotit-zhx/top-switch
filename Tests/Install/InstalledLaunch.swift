import AppKit
import Foundation

// The runner is disposable. Never open an additional product instance on a developer's Mac.
guard ProcessInfo.processInfo.environment["RUNNER_ENVIRONMENT"] == "github-hosted",
    ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
    CommandLine.arguments.count == 2,
    NSRunningApplication.runningApplications(withBundleIdentifier: "com.topswitch.app").isEmpty
else {
    exit(2)
}

func eventually(_ description: String, timeout: TimeInterval = 15, check: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !check() {
        guard Date() < deadline else {
            throw NSError(
                domain: "TopSwitch.FirstLaunch",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: description]
            )
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    }
    print("PASS", description)
}

let executable = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
let bundle = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

// LaunchServices starts a separate app, like opening it in Finder. A direct child
// of the CI agent can inherit the agent's Accessibility consent.
func openInstalledApp(_ args: [String]) throws -> NSRunningApplication {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    task.arguments = [bundle.path] + (args.isEmpty ? [] : ["--args"] + args)
    try task.run()
    task.waitUntilExit()
    var installed: NSRunningApplication?
    try eventually("LaunchServices starts the installed copy") {
        installed = NSRunningApplication.runningApplications(withBundleIdentifier: "com.topswitch.app")
            .first { !$0.isTerminated && $0.executableURL?.resolvingSymlinksInPath().path == executable.path }
        return task.terminationStatus == 0 && installed != nil
    }
    guard let app = installed else {
        throw NSError(
            domain: "TopSwitch.FirstLaunch",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Installed app process disappeared after launch"]
        )
    }
    return app
}

// Inspect only this app's window bounds. No screenshot or Accessibility access.
// A delayed reopen notification must not slip through after the old guide is first observed.
func expectOnlyGuide(_ app: NSRunningApplication, _ description: String) throws {
    var sizes: [CGSize] = []
    var stableSince: TimeInterval?
    do {
        try eventually(description) {
            guard !app.isTerminated,
                let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
            else {
                return false
            }
            sizes = list.compactMap { item in
                guard item[kCGWindowOwnerPID as String] as? Int32 == app.processIdentifier,
                    item[kCGWindowLayer as String] as? Int == 0,
                    let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                    let rect = CGRect(dictionaryRepresentation: bounds),
                    rect.height > 150
                else {
                    return nil
                }
                return rect.size
            }
            let processes = NSRunningApplication.runningApplications(withBundleIdentifier: "com.topswitch.app")
                .filter { !$0.isTerminated }
            guard processes.count == 1, processes.first?.processIdentifier == app.processIdentifier,
                sizes.count == 1, (400...450).contains(sizes[0].width), sizes[0].height > 250
            else {
                stableSince = nil
                return false
            }
            let now = ProcessInfo.processInfo.systemUptime
            if let stableSince { return now - stableSince >= 1 }
            stableSince = now
            return false
        }
    } catch {
        print("App stopped:", app.isTerminated, "Launched:", app.isFinishedLaunching, "App window sizes:", sizes)
        throw error
    }
}

func testInstall() throws {
    print("Test host Accessibility:", AXIsProcessTrusted(), "Displays:", NSScreen.screens.count)
    let first = try openInstalledApp([])
    defer { if !first.isTerminated { first.terminate() } }
    try expectOnlyGuide(first, "Fresh launch opens only the permission guide")

    // Only the duplicate needs to bypass LaunchServices to exercise the single-instance guard.
    let reopen = Process()
    reopen.executableURL = executable
    reopen.arguments = ["--open-settings"]
    try reopen.run()
    defer { if reopen.isRunning { reopen.terminate() } }
    try eventually("Duplicate launch exits cleanly") { !reopen.isRunning && reopen.terminationStatus == 0 }
    try expectOnlyGuide(first, "Duplicate settings request stays in the original permission guide")
    first.terminate()
    try eventually("Test process stops") { first.isTerminated }
    let next = try openInstalledApp(["--open-settings"])
    defer { if !next.isTerminated { next.terminate() } }
    try expectOnlyGuide(next, "Reopen after quit displays only the permission guide")
}

do {
    try testInstall()
} catch {
    fputs("First launch failed: \(error.localizedDescription)\n", stderr)
    exit(1)
}
