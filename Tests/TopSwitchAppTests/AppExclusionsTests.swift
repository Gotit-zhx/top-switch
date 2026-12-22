import AppKit
import Combine
import Foundation
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("AppExclusions", .serialized)
    struct AppExclusionsTests {
        @Test("Blocklist, allowlist, bundle import, menu action pinning, and reset semantics (X01-X25)")
        func exclusionsFullMatrix() throws {
            let (suite, defaults) = AppTestHarness.makeSuite("exclusions")
            defer { defaults.removePersistentDomain(forName: suite) }

            let model = AppExclusions(defaults: defaults)
            let remoteID = "org.test.Remote"
            model.updateFrontmost(bundleID: remoteID, name: "Remote")
            #expect(model.excludedAppName == nil)
            #expect((defaults.persistentDomain(forName: suite) ?? [:]).isEmpty)

            // X02-X03: opening TopSwitch does not overwrite frontmost app
            model.updateFrontmost(bundleID: "com.topswitch.app", name: "TopSwitch")
            model.applyCurrentAction()
            #expect(
                model.excludedAppName == "Remote" && model.applications.count == 1 && model.currentAppName == "Remote")
            model.updateFrontmost(bundleID: "com.topswitch.app", name: "TopSwitch")
            #expect(model.excludedAppName == "Remote")

            // X04-X09: case-insensitive bundle ID matching, duplicate feedback, removal, blank names
            let reloaded = AppExclusions(defaults: defaults)
            reloaded.updateFrontmost(bundleID: remoteID.lowercased(), name: "远程桌面")
            #expect(reloaded.excludedAppName == "远程桌面")
            reloaded.addApplications([reloaded.currentApp])
            #expect(reloaded.applications.count == 1 && reloaded.feedbackKey == "exclusions.duplicate")

            reloaded.updateFrontmost(bundleID: "org.test.other", name: "Remote")
            #expect(reloaded.excludedAppName == nil)
            reloaded.applyCurrentAction()
            reloaded.applyCurrentAction()
            #expect(reloaded.excludedAppName == nil && reloaded.applications.map(\.bundleID) == [remoteID])

            reloaded.updateFrontmost(bundleID: remoteID, name: "  ")
            #expect(reloaded.excludedAppName != nil)
            reloaded.updateFrontmost(nil)
            #expect(reloaded.currentAppName == nil && reloaded.excludedAppName == nil)

            // X10: 100 rapid transitions emit exact transitions without extra publishes
            var transitions: [String?] = []
            let token = reloaded.$exclusion.dropFirst().sink { transitions.append($0?.name) }
            for index in 0..<100 {
                reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
                reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
                reloaded.updateFrontmost(bundleID: "org.test.\(index)", name: "Other")
            }
            token.cancel()
            #expect(transitions == Array(repeating: ["Remote", nil] as [String?], count: 100).flatMap { $0 })
            #expect(AppExclusions(defaults: defaults).applications == reloaded.applications)

            // X11-X12: importing .app bundles filters invalid, duplicate, and self
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            func stub(_ name: String, _ id: String?) throws -> URL {
                let url = folder.appendingPathComponent(name + ".app", isDirectory: true)
                let contents = url.appendingPathComponent("Contents", isDirectory: true)
                try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
                var info: [String: Any] = ["CFBundlePackageType": "APPL", "CFBundleName": name]
                info["CFBundleIdentifier"] = id
                let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                try data.write(to: contents.appendingPathComponent("Info.plist"))
                return url
            }
            let slides = try stub("Slides", "org.test.slides")
            let game = try stub("Game", "org.test.game")
            let invalid = try stub("Invalid", nil)
            let own = try stub("TopSwitch", "com.topswitch.app")
            reloaded.addApplications(at: [slides, game, slides, invalid])
            #expect(reloaded.applications.map(\.name) == ["Game", "Remote", "Slides"])
            #expect(reloaded.feedbackKey == "exclusions.invalid")
            reloaded.addApplications(at: [own])
            #expect(reloaded.applications.count == 3 && reloaded.feedbackKey == "exclusions.self")

            // X13-X16: reset and pinned MenuAction
            reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
            reloaded.reset()
            #expect(
                reloaded.excludedAppName == nil && reloaded.feedbackKey == nil
                    && AppExclusions(defaults: defaults).applications.isEmpty)

            let savedAdd = try #require(reloaded.menuAction)
            reloaded.updateFrontmost(bundleID: "org.test.game", name: "Game")
            reloaded.apply(savedAdd)
            reloaded.apply(savedAdd)
            #expect(
                reloaded.excludedAppName == nil && reloaded.applications.map(\.name) == ["Remote"]
                    && reloaded.feedbackKey == nil)

            reloaded.applyCurrentAction()
            let savedRemove = try #require(reloaded.menuAction)
            reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
            reloaded.apply(savedRemove)
            #expect(
                savedRemove.remove && reloaded.applications.map(\.name) == ["Remote"]
                    && reloaded.excludedAppName == "Remote")

            reloaded.updateFrontmost(nil)
            #expect(reloaded.menuAction == nil)

            // X17-X25: blocklist vs allowlist matrix, unidentified app handling, and mode-change invalidation
            let session = SwitchingSession(defaults: defaults)
            let settings = TopSwitchSettings(userDefaults: defaults)
            let state = AppState(
                settings: settings,
                launchAtLogin: LaunchAtLoginManager(service: MockLoginService()),
                session: session,
                navigationDefaults: defaults
            )
            state.isAccessibilityTrusted = true
            let rules = session.exclusions
            func listening() -> Bool { session.shouldListen(trusted: true, config: settings.configSnapshot()) }

            let cases: [(Bool, Bool, String)] = [
                (false, false, "exclusions.add_named"),
                (false, true, "exclusions.remove"),
                (true, false, "exclusions.allow_named"),
                (true, true, "exclusions.disallow_named")
            ]
            for (allow, listed, key) in cases {
                rules.reset()
                rules.updateFrontmost(bundleID: remoteID, name: "Remote")
                rules.isAllowlistMode = allow
                if listed { rules.applyCurrentAction() }
                let enabled = allow == listed
                state.isEventTapRunning = enabled
                let action = try #require(rules.menuAction)
                #expect(listening() == enabled && SwitchingStatus(state) == (enabled ? .active : .excluded))
                #expect(
                    action.title == L10n.format(key, "Remote") && action.remove == listed
                        && action.currentlyPaused == !enabled)

                rules.apply(action)
                state.isEventTapRunning = !enabled
                let reopened = AppExclusions(defaults: defaults)
                reopened.updateFrontmost(bundleID: remoteID.lowercased(), name: "Remote")
                #expect(listening() != enabled && SwitchingStatus(state) == (enabled ? .excluded : .active))
                #expect(
                    reopened.isAllowlistMode == allow && reopened.menuAction?.remove == !listed
                        && reopened.excludedAppName == rules.excludedAppName)
            }

            rules.updateFrontmost(nil)
            #expect(!listening() && rules.menuAction == nil)
            #expect(
                !SwitchingSession(defaults: defaults).shouldListen(trusted: true, config: settings.configSnapshot()))

            rules.updateFrontmost(bundleID: remoteID, name: "Remote")
            let staleAction = try #require(rules.menuAction)
            rules.isAllowlistMode = false
            rules.apply(staleAction)
            #expect(rules.applications.isEmpty && listening())

            rules.isAllowlistMode = true
            rules.applyCurrentAction()
            var resetChanges = 0
            session.onChange = { resetChanges += 1 }
            rules.reset()
            #expect(listening() && resetChanges == 0)

            rules.applyCurrentAction()
            state.isEventTapRunning = false
            let recovery = try #require(rules.menuAction)
            rules.updateFrontmost(bundleID: "org.test.editor", name: "Editor")
            rules.applyCurrentAction()
            rules.apply(recovery)
            #expect(recovery.currentlyPaused && rules.applications.map(\.name) == ["Editor"] && !listening())

            rules.applyCurrentAction()
            state.isEventTapRunning = true
            #expect(listening() && SwitchingStatus(state) == .active)
            settings.isEnabled = false
            #expect(!listening() && SwitchingStatus(state) == .paused)
        }
    }
}
