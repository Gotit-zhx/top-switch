import CoreGraphics
import Foundation
import Testing
import os

@testable import TopSwitchCore

private final class MockSkyLightBridge: SkyLightBridging, @unchecked Sendable {
    private let state: OSAllocatedUnfairLock<SpaceDiagnostics>

    var isAvailable: Bool { true }
    var screensHaveSeparateSpaces: Bool { true }

    init(diagnostics: SpaceDiagnostics) {
        self.state = OSAllocatedUnfairLock(initialState: diagnostics)
    }

    func readHotKeyBinding(for direction: SpaceDirection) -> SpaceHotKeyBinding? {
        state.withLock { direction == .left ? $0.left : $0.right }
    }

    func readHotKeyBinding(id hotKeyID: Int32, enabledOnly: Bool) -> SpaceHotKeyBinding? {
        nil
    }

    func diagnostics(atQuartzPoint point: CGPoint?) -> SpaceDiagnostics {
        state.withLock { $0 }
    }

    func displayID(atQuartzPoint point: CGPoint) -> CGDirectDisplayID? {
        nil
    }
}

@Suite("SpaceSwitcher and Diagnostics")
struct SpaceSwitcherTests {
    @Test("SpaceBoundaryChecker blocks wraparound across 156 combinations and handles unknown/empty spaces (D07-D08)")
    func spaceBoundaryChecker() {
        for count in 1...12 {
            let ids = (0..<count).map { Int64(500 - $0 * 13) }
            for (index, id) in ids.enumerated() {
                for direction in [SpaceDirection.left, .right] {
                    let expected = (direction == .left ? index > 0 : index < count - 1)
                    #expect(SpaceBoundaryChecker.canMove(direction, currentSpaceID: id, spaceIDs: ids) == expected)
                }
            }
        }
        for direction in [SpaceDirection.left, .right] {
            #expect(!SpaceBoundaryChecker.canMove(direction, currentSpaceID: 7, spaceIDs: []))
            #expect(!SpaceBoundaryChecker.canMove(direction, currentSpaceID: 7, spaceIDs: [1, 3, 5]))
        }
    }

    @Test("SpaceDiagnostics enforces boundary, validity, and duplicate shortcut safety (B01-B09)")
    func spaceDiagnosticsSafety() {
        let left = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveLeftASpace,
            keyCode: CGKeyCode(VirtualKeyCode.leftArrow),
            flags: [.maskControl, .maskSecondaryFn],
            isEnabled: true
        )
        let right = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveRightASpace,
            keyCode: CGKeyCode(VirtualKeyCode.rightArrow),
            flags: [.maskControl, .maskSecondaryFn],
            isEnabled: true
        )
        let disabled = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveLeftASpace,
            keyCode: CGKeyCode(VirtualKeyCode.leftArrow),
            flags: .maskControl,
            isEnabled: false
        )
        func snapshot(
            _ current: Int64? = 11,
            ids: [Int64] = [56, 11, 32],
            lhs: SpaceHotKeyBinding? = left,
            rhs: SpaceHotKeyBinding? = right
        ) -> SpaceDiagnostics {
            SpaceDiagnostics(currentSpaceID: current, spaceIDs: ids, left: lhs, right: rhs)
        }
        let both: [SpaceDirection] = [.left, .right]

        // B01
        let mid = snapshot()
        #expect(mid.position == 2)
        #expect(mid.count == 3)
        #expect(left.displayString == "⌃←")
        #expect(right.displayString == "⌃→")
        #expect(mid.availableBinding(for: .left) == left)
        #expect(mid.availableBinding(for: .right) == right)

        // B02
        let single = snapshot(ids: [11])
        #expect(single.position == 1)
        #expect(single.count == 1)
        #expect(both.allSatisfy { single.availability($0) == .singleSpace && single.availableBinding(for: $0) == nil })

        // B03
        let unknown = [snapshot(nil), snapshot(ids: []), snapshot(22), snapshot(ids: [11, 77, 77])]
        for state in unknown {
            #expect(state.position == nil)
            #expect(state.count == nil)
            #expect(
                both.allSatisfy {
                    state.availability($0) == .spacesUnavailable && state.availableBinding(for: $0) == nil
                })
        }

        // B04
        for direction in both {
            let opposite: SpaceDirection = direction == .left ? .right : .left
            let edge = snapshot(direction == .left ? 56 : 32)
            #expect(edge.availability(direction) == .atBoundary)
            #expect(edge.availableBinding(for: direction) == nil)
            #expect(edge.availability(opposite) == .ready)
            #expect(edge.availableBinding(for: opposite) != nil)
        }

        // B05-B06
        let off = snapshot(lhs: disabled)
        #expect(off.availability(.left) == .shortcutDisabled)
        #expect(off.availableBinding(for: .left) == nil)
        #expect(off.availableBinding(for: .right) == right)

        let missing = snapshot(rhs: nil)
        #expect(missing.availability(.right) == .shortcutUnavailable)
        #expect(missing.availableBinding(for: .right) == nil)
        #expect(missing.availableBinding(for: .left) == left)

        // B07
        let custom = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveLeftASpace,
            keyCode: 35,
            flags: [.maskAlternate, .maskControl],
            isEnabled: true
        )
        let function = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveRightASpace,
            keyCode: 120,
            flags: [],
            isEnabled: true
        )
        let assigned = snapshot(lhs: custom, rhs: function)
        #expect(assigned.availableBinding(for: .left) == custom)
        #expect(assigned.availableBinding(for: .right) == function)
        #expect(custom.displayString == "⌃⌥P")
        #expect(function.displayString == "F2")

        // B08
        let invalid = [
            SpaceHotKeyBinding(hotKeyID: 79, keyCode: 0, flags: [], isEnabled: true),
            SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskSecondaryFn, isEnabled: true),
            SpaceHotKeyBinding(hotKeyID: 79, keyCode: 55, flags: .maskControl, isEnabled: true),
            SpaceHotKeyBinding(hotKeyID: 79, keyCode: 0xffff, flags: .maskControl, isEnabled: true),
            right
        ]
        for binding in invalid {
            #expect(snapshot(lhs: binding).availableBinding(for: .left) == nil)
        }

        // B09
        let sameBinding = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 123, flags: .maskControl, isEnabled: true)
        #expect(both.allSatisfy { snapshot(rhs: sameBinding).availability($0) == .shortcutUnavailable })
    }

    @Test("SkyLightHotKeyBridge parses display spaces safely and builds synthetic hotkey events (B10-B14)")
    func displaySpacesParsingAndEventSynthesis() throws {
        typealias Entry = [String: Any]
        let main = UUID()
        let other = UUID()
        func display(_ identifier: String, current: Int, spaces: [Entry]) -> Entry {
            ["Display Identifier": identifier, "Current Space": ["ManagedSpaceID": current], "Spaces": spaces]
        }
        let first = display(main.uuidString, current: 7, spaces: [["ManagedSpaceID": 7]])
        let second = display(other.uuidString.lowercased(), current: 9, spaces: [["id64": 5], ["id64": 9]])
        func read(_ entries: [Entry], separate: Bool = true) -> (currentSpaceID: Int64, spaceIDs: [Int64])? {
            SkyLightHotKeyBridge.parseDisplaySpaces(entries, target: other, main: main, separateSpaces: separate)
        }

        // B10
        let actual = try #require(read([first, second]))
        #expect(actual.currentSpaceID == 9)
        #expect(actual.spaceIDs == [5, 9])

        // B11
        #expect(read([]) == nil)
        #expect(read([first]) == nil)
        #expect(read([first, second, second]) == nil)

        // B12
        let shared = display("Main", current: 5, spaces: [["id64": 5], ["id64": 9]])
        #expect(read([shared], separate: false)?.currentSpaceID == 5)
        #expect(read([first], separate: false)?.currentSpaceID == 7)
        #expect(read([shared]) == nil)
        #expect(read([shared, first], separate: false) == nil)

        // B13
        let malformed: [[Entry]] = [
            [["id64": 9], [:]],
            [["id64": 9], ["id64": true]],
            [["id64": 9], ["id64": 1.5]],
            [["id64": 9], ["id64": 9]],
            [["id64": 5]]
        ]
        for spaces in malformed {
            #expect(read([display(other.uuidString, current: 9, spaces: spaces)]) == nil)
        }

        // B14
        let custom = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveLeftASpace,
            keyCode: 35,
            flags: [.maskAlternate, .maskControl],
            isEnabled: true
        )
        let events = try #require(SystemSpaceSwitcher.hotKeyEvents(for: custom))
        #expect(events.count == 6)
        #expect(events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [59, 58, 35, 35, 58, 59])
        #expect(events[2].type == .keyDown)
        #expect(events[3].type == .keyUp)
        #expect(events[2].flags == custom.flags)
        #expect(events.last?.flags == [])
        #expect(
            events.allSatisfy {
                $0.getIntegerValueField(.eventSourceUserData) == TopSwitchConstants.syntheticEventUserData
            })
    }

    @Test("SystemSpaceSwitcher honors injected SkyLightBridging without touching live SkyLight")
    func systemSpaceSwitcherDependencyInjection() {
        let disabledLeft = SpaceHotKeyBinding(
            hotKeyID: SymbolicHotKeyID.moveLeftASpace,
            keyCode: CGKeyCode(VirtualKeyCode.leftArrow),
            flags: .maskControl,
            isEnabled: false
        )
        let mockDiagnostics = SpaceDiagnostics(
            currentSpaceID: 1,
            spaceIDs: [1],
            left: disabledLeft,
            right: nil
        )
        let bridge = MockSkyLightBridge(diagnostics: mockDiagnostics)
        let switcher = SystemSpaceSwitcher(bridge: bridge)
        #expect(!switcher.requestSwitch(.left, atPoint: .zero))
        #expect(!switcher.requestSwitch(.right, atPoint: .zero))
    }

    @Test("Live read-only SkyLight diagnostics are self-consistent across screens (B15-B16, D09)")
    @MainActor
    func liveSkyLightReadOnlyDiagnostics() {
        let outside = SkyLightHotKeyBridge.shared.diagnostics(atQuartzPoint: CGPoint(x: -50_000_000, y: -50_000_000))
        #expect(outside.availability(.left) == .spacesUnavailable)
        #expect(outside.availability(.right) == .spacesUnavailable)

        let regions = MenuBarHitTester.currentScreenRegions()
        #expect(!regions.isEmpty)
        for region in regions {
            let rect = region.menuBarQuartzRect
            let point = CGPoint(x: rect.midX, y: rect.minY)
            #expect(region.contains(quartzPoint: point))
            let state = SkyLightHotKeyBridge.shared.diagnostics(atQuartzPoint: point)
            if let count = state.count, let position = state.position {
                #expect(count > 0)
                #expect(position > 0 && position <= count)
            }
        }
    }
}
