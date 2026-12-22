import AppKit
import Foundation
import ServiceManagement
import SwiftUI
import Testing
import os

@testable import TopSwitchApp
@testable import TopSwitchCore

@Suite("TopSwitchApp", .serialized)
enum TopSwitchAppSuite {}

struct AccessibleItem {
    let role: NSAccessibility.Role?
    let name: String
    let value: String
    let identifier: String
}

@MainActor
enum AppTestHarness {
    private static var initializedApp = false

    static func ensureApplication() {
        guard !initializedApp else { return }
        initializedApp = true
        NSApplication.shared.setActivationPolicy(.prohibited)
    }

    static func makeSuite(_ tag: String) -> (String, UserDefaults) {
        let name = "com.topswitch.tests.\(tag).\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else {
            preconditionFailure("Unable to create isolated UserDefaults suite \(name)")
        }
        defaults.removePersistentDomain(forName: name)
        return (name, defaults)
    }

    static func visitAccessibleItems(_ view: some View, inspect: (AccessibleItem, AnyObject) -> Void) {
        ensureApplication()
        let host = NSHostingController(rootView: view.environment(\.accessibilityEnabled, true))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: host.view.fittingSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = host
        defer { window.contentViewController = nil }
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        host.view.layoutSubtreeIfNeeded()

        var visited = Set<ObjectIdentifier>()
        func visit(_ node: AnyObject) {
            guard visited.insert(ObjectIdentifier(node)).inserted else { return }
            func text(_ selector: Selector) -> String? {
                guard let object = node as? NSObject,
                    object.responds(to: selector),
                    let value = object.perform(selector)?.takeUnretainedValue()
                else {
                    return nil
                }
                if let rich = value as? NSAttributedString { return rich.string }
                return (value as? String) ?? (value as? NSNumber)?.stringValue
            }
            let label = text(#selector(NSAccessibilityProtocol.accessibilityLabel)) ?? ""
            let description = text(#selector(NSAccessibilityProtocol.accessibilityValueDescription)) ?? ""
            let identifier = text(#selector(NSAccessibilityProtocol.accessibilityIdentifier)) ?? ""
            let item = AccessibleItem(
                role: node.accessibilityRole?(),
                name: label.isEmpty ? (text(#selector(NSAccessibilityProtocol.accessibilityTitle)) ?? "") : label,
                value: description.isEmpty
                    ? (text(#selector(NSAccessibilityProtocol.accessibilityValue)) ?? "") : description,
                identifier: identifier
            )
            inspect(item, node)
            for child in node.accessibilityChildren?() ?? [] { visit(child as AnyObject) }
        }
        visit(host.view)
    }

    static func accessibleItems(_ view: some View) -> [AccessibleItem] {
        var items: [AccessibleItem] = []
        visitAccessibleItems(view) { item, _ in items.append(item) }
        return items
    }

    static func pressAccessibleButton(_ title: String, in view: some View) -> Bool {
        var pressed = false
        visitAccessibleItems(view) { item, node in
            guard !pressed, item.role == .button || item.role == .link, item.name == title else { return }
            if let cell = node as? NSButtonCell, let button = cell.controlView as? NSButton,
                button.isEnabled, let action = button.action
            {
                pressed = button.sendAction(action, to: button.target)
            } else {
                pressed = node.accessibilityPerformPress?() == true
            }
        }
        return pressed
    }
}

final class MockEventTapController: EventTapControlling, @unchecked Sendable {
    struct State: Sendable {
        var isRunning = false
        var mayStart = true
        var starts = 0
        var pauses = 0
        var healthyChecks = 0
        var onAccessibilityRevoked: (@Sendable () -> Void)?
        var onServiceInterrupted: (@Sendable () -> Void)?
    }

    let state = OSAllocatedUnfairLock(initialState: State())

    var isRunning: Bool {
        get { state.withLock { $0.isRunning } }
        set { state.withLock { $0.isRunning = newValue } }
    }

    var mayStart: Bool {
        get { state.withLock { $0.mayStart } }
        set { state.withLock { $0.mayStart = newValue } }
    }

    var starts: Int { state.withLock { $0.starts } }
    var pauses: Int { state.withLock { $0.pauses } }
    var healthyChecks: Int { state.withLock { $0.healthyChecks } }

    var onAccessibilityRevoked: (@Sendable () -> Void)? {
        get { state.withLock { $0.onAccessibilityRevoked } }
        set { state.withLock { $0.onAccessibilityRevoked = newValue } }
    }

    var onServiceInterrupted: (@Sendable () -> Void)? {
        get { state.withLock { $0.onServiceInterrupted } }
        set { state.withLock { $0.onServiceInterrupted = newValue } }
    }

    @discardableResult
    func start() -> Bool {
        state.withLock { st in
            st.starts += 1
            st.isRunning = st.mayStart
            return st.isRunning
        }
    }

    func stop() {
        state.withLock { $0.isRunning = false }
    }

    func setPaused(_ paused: Bool) {
        state.withLock { st in
            if paused {
                st.pauses += 1
                st.isRunning = false
            } else if !st.isRunning {
                st.starts += 1
                st.isRunning = st.mayStart
            }
        }
    }

    func cancelSpaceSwitching() {}
    func cancelAppSwitching() {}
    func ensureHealthyAndPrioritized(forceReinstall: Bool) {
        state.withLock { $0.healthyChecks += 1 }
    }
    func updateMenuBarRegions(_ regions: [ScreenMenuBarRegion]) {}
}

@MainActor
final class MockLoginService: LoginServiceProviding {
    var status: SMAppService.Status = .notRegistered
    var shouldThrowOnRegister = false
    var shouldThrowOnUnregister = false
    var openLoginItemsCalls = 0

    func register() throws {
        if shouldThrowOnRegister {
            throw NSError(domain: "TopSwitch.Tests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Register failed"])
        }
        status = .enabled
    }

    func unregister() throws {
        if shouldThrowOnUnregister {
            throw NSError(
                domain: "TopSwitch.Tests", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unregister failed"])
        }
        status = .notRegistered
    }

    func openSystemSettingsLoginItems() {
        openLoginItemsCalls += 1
    }
}

@MainActor
final class MockHotKeyMonitor: HotKeyRegistering {
    var shouldSucceed = true
    var registeredCombos: [KeyCombo] = []
    var stopCount = 0

    @discardableResult
    func start(hotKey: KeyCombo) -> Bool {
        registeredCombos.append(hotKey)
        return shouldSucceed
    }

    func stop() {
        stopCount += 1
    }
}

@MainActor
extension AppExclusions {
    func applyCurrentAction() {
        if let action = menuAction { apply(action) }
    }
}

@MainActor
extension ShortcutRecorderController {
    func replayLocalKey(
        _ code: UInt16,
        flags: NSEvent.ModifierFlags = [],
        type: NSEvent.EventType = .keyDown
    ) -> Bool {
        guard
            let event = NSEvent.keyEvent(
                with: type,
                location: .zero,
                modifierFlags: flags,
                timestamp: 1,
                windowNumber: 0,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: code
            )
        else {
            return false
        }
        return handleLocalEvent(event) == nil
    }
}
