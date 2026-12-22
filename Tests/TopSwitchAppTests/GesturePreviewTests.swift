import AppKit
import Combine
import Foundation
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("GesturePreview", .serialized)
    struct GesturePreviewTests {
        @Test("Interactive gesture preview, pad hit containment, and sensitivity undo/restore (P01-P23)")
        func gesturePreviewAndSensitivityUndo() throws {
            AppTestHarness.ensureApplication()
            let preview = GesturePreviewSession()
            let (suite, defaults) = AppTestHarness.makeSuite("preview")
            defer { defaults.removePersistentDomain(forName: suite) }

            let settings = TopSwitchSettings(userDefaults: defaults)
            settings.isEnabled = false
            settings.enableSpaceSwitching = false
            settings.enableAppSwitching = false
            settings.swipeThresholdPt = 24
            let original = settings.configSnapshot()

            func makeEvent(
                _ ms: Int,
                _ dy: Int32,
                dx: Int32 = 0,
                phase: CGScrollPhase? = nil,
                momentum: Int64 = 0,
                natural: Bool = false,
                synthetic: Bool = false
            ) throws -> NSEvent {
                let e = try #require(
                    CGEvent(
                        scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0)
                )
                e.timestamp = UInt64(ms) * 1_000_000
                e.location = CGPoint(x: 50, y: 50)
                e.setIntegerValueField(.eventSourceUnixProcessID, value: synthetic ? 123 : 0)
                e.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
                e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
                e.setIntegerValueField(.scrollWheelEventIsContinuous, value: phase != nil || momentum != 0 ? 1 : 0)
                e.setIntegerValueField(try #require(CGEventField(rawValue: 137)), value: natural ? 1 : 0)
                return try #require(NSEvent(cgEvent: e))
            }

            func send(_ event: NSEvent) {
                preview.receive(event, config: settings.configSnapshot(), at: event.timestamp)
            }

            // P01-P03
            send(try makeEvent(1000, 12, phase: .began))
            #expect(preview.feedback == .progress(12) && preview.steps == 0)
            send(try makeEvent(1010, 12, phase: .changed))
            send(try makeEvent(1020, -65, phase: .changed))
            send(try makeEvent(1030, 0, phase: .ended))
            send(try makeEvent(1040, -35, momentum: 1))
            #expect(preview.feedback == .space(.left) && preview.steps == 1)
            send(try makeEvent(1500, 26, phase: .began, natural: true))
            #expect(preview.feedback == .space(.right) && preview.steps == 2)

            // P04-P07
            preview.mode = .apps
            #expect(preview.feedback == .idle && preview.steps == 0)
            send(try makeEvent(1510, 0, dx: -24, phase: .began))
            send(try makeEvent(1520, 0, dx: -24, phase: .changed))
            send(try makeEvent(1530, 0, dx: 24, phase: .changed))
            #expect(preview.feedback == .app(.previous) && preview.steps == 3)
            #expect(
                settings.configSnapshot() == original
                    && TopSwitchSettings(userDefaults: defaults).configSnapshot() == original)

            settings.invertAppSwitchWheelVertical = true
            send(try makeEvent(1700, 10))
            #expect(preview.feedback == .app(.next) && preview.steps == 4)

            // P08-P11, P19-P20
            preview.mode = .spaces
            settings.wheelCooldownSeconds = 0.40
            send(try makeEvent(2100, 10))
            send(try makeEvent(2490, 10))
            #expect(preview.feedback == .filtered && preview.steps == 1)
            send(try makeEvent(2510, 10))
            #expect(preview.feedback == .space(.left) && preview.steps == 2)

            preview.reset()
            preview.receive(try makeEvent(1000, 10), config: settings.configSnapshot(), at: 3.00)
            preview.receive(try makeEvent(2000, 10), config: settings.configSnapshot(), at: 3.39)
            #expect(preview.feedback == .filtered && preview.steps == 1)

            preview.reset()
            preview.receive(try makeEvent(2000, 10), config: settings.configSnapshot(), at: 4.00)
            preview.receive(try makeEvent(2010, 10), config: settings.configSnapshot(), at: 4.41)
            #expect(preview.feedback == .space(.left) && preview.steps == 2)

            preview.reset()
            send(try makeEvent(2700, 8, phase: .began, synthetic: true))
            #expect(preview.feedback == .smooth)

            preview.reset()
            settings.swipeThresholdPt = 8
            send(try makeEvent(2800, 8, phase: .began))
            #expect(preview.feedback == .space(.left) && preview.steps == 1)

            // P12-P13: pad boundary containment
            let first = try makeEvent(2900, 1, phase: .began)
            let location = first.locationInWindow
            let parent = NSView(frame: NSRect(origin: .zero, size: CGSize(width: 2048, height: 2048)))
            let pad = GesturePreviewPad(frame: NSRect(x: location.x - 10, y: location.y - 10, width: 100, height: 60))
            parent.addSubview(pad)
            var calls = 0
            pad.receive = { _ in calls += 1 }
            pad.scrollWheel(with: try makeEvent(2890, 4, phase: .changed))
            pad.scrollWheel(with: first)
            #expect(calls == 1)
            pad.setFrameOrigin(NSPoint(x: location.x + 120, y: location.y))
            pad.scrollWheel(with: try makeEvent(2910, 4, phase: .changed))
            pad.scrollWheel(with: try makeEvent(2920, 4))
            #expect(calls == 1)

            pad.setFrameOrigin(NSPoint(x: location.x - 10, y: location.y - 10))
            pad.scrollWheel(with: try makeEvent(3000, 1, phase: .began))
            pad.scrollWheel(with: try makeEvent(3010, 0, phase: .ended))
            pad.scrollWheel(with: try makeEvent(3500, 4, phase: .changed))
            #expect(calls == 3)

            // P14-P18, P21-P23: sensitivity undo/restore & trigger summary
            let navigation = SettingsNavigationState()
            let before = settings.configSnapshot()
            let start = settings.sensitivity
            navigation.tune(settings, threshold: 17)
            navigation.tune(settings, threshold: 31)
            navigation.tune(settings, cooldown: 0.48)
            #expect(
                navigation.previousSensitivity == start && settings.swipeThresholdPt == 31
                    && settings.wheelCooldownSeconds == 0.48)

            navigation.selectedTab = .checks
            navigation.selectedTab = .sensitivity
            navigation.restore(.defaults, to: settings)
            #expect(
                settings.sensitivity == .defaults && settings.invertAppSwitchWheelVertical && !settings.isEnabled
                    && navigation.previousSensitivity == start)

            if let old = navigation.previousSensitivity { navigation.restore(old, to: settings) }
            #expect(
                navigation.previousSensitivity == nil && settings.configSnapshot() == before
                    && TopSwitchSettings(userDefaults: defaults).configSnapshot() == before)

            navigation.tune(settings, cooldown: 0.22)
            navigation.tune(settings, cooldown: start.cooldown)
            #expect(navigation.previousSensitivity == nil)

            navigation.tune(settings, threshold: 19)
            navigation.forgetSensitivity()
            #expect(
                navigation.previousSensitivity == nil
                    && TopSwitchSettings(userDefaults: defaults).swipeThresholdPt == 19)

            settings.appSwitchModifier = [.control, .shift]
            #expect(
                settings.triggerSummary(apps: true)
                    == L10n.format("shortcuts.app_trigger.subtitle.modifier", settings.appSwitchModifier.compactSymbols)
            )
            settings.appSwitchModifier = []
            #expect(settings.triggerSummary(apps: true) == L10n.string("shortcuts.app_trigger.subtitle.direct"))

            var changes = 0
            let observation = settings.objectWillChange.sink { changes += 1 }
            navigation.tune(settings, threshold: settings.swipeThresholdPt, cooldown: settings.wheelCooldownSeconds)
            withExtendedLifetime(observation) {
                #expect(changes == 0)
            }
        }
    }
}
