import CoreGraphics
import Foundation

/// 应用切换抽象协议
public protocol AppSwitching: Sendable {
    func step(_ direction: AppSwitchDirection)
    func commit()
    func cancel()
    func resetIfNeeded()
}

/// 通过 CGEvent 精确维持 Command 按住态并发送 Tab / Shift+Tab，直接调用 macOS 原生 ⌘+Tab 应用切换界面
public final class NativeAppSwitcher: AppSwitching, @unchecked Sendable {
    /// 防 EventTap 自环的合成事件标记 ('TSWH')
    public static let syntheticEventUserData: Int64 = 0x5453_5748

    private enum VirtualKey {
        static let tab: CGKeyCode = 0x30
        static let escape: CGKeyCode = 0x35
        static let command: CGKeyCode = 0x37
        static let shift: CGKeyCode = 0x38
    }

    private let lock = NSLock()
    private var isCommandHeld: Bool = false
    private var eventSource: CGEventSource?

    public init() {}

    deinit {
        resetIfNeeded()
    }

    public func step(_ direction: AppSwitchDirection) {
        lock.lock()
        let source = ensureEventSourceLocked()
        let needCommandDown = !isCommandHeld
        if needCommandDown {
            isCommandHeld = true
        }
        lock.unlock()

        if needCommandDown {
            postKeyEvent(source: source, virtualKey: VirtualKey.command, keyDown: true, flags: .maskCommand)
            usleep(2000) // 给 WindowServer / Dock 2ms 建立 Command 按住态
        }

        switch direction {
        case .next:
            postKeyEvent(source: source, virtualKey: VirtualKey.tab, keyDown: true, flags: .maskCommand)
            postKeyEvent(source: source, virtualKey: VirtualKey.tab, keyDown: false, flags: .maskCommand)

        case .previous:
            let shiftCmd: CGEventFlags = [.maskCommand, .maskShift]
            postKeyEvent(source: source, virtualKey: VirtualKey.shift, keyDown: true, flags: shiftCmd)
            postKeyEvent(source: source, virtualKey: VirtualKey.tab, keyDown: true, flags: shiftCmd)
            postKeyEvent(source: source, virtualKey: VirtualKey.tab, keyDown: false, flags: shiftCmd)
            postKeyEvent(source: source, virtualKey: VirtualKey.shift, keyDown: false, flags: .maskCommand)
        }
    }

    public func commit() {
        lock.lock()
        guard isCommandHeld else {
            lock.unlock()
            return
        }
        let source = ensureEventSourceLocked()
        isCommandHeld = false
        eventSource = nil
        lock.unlock()

        usleep(1000)
        postKeyEvent(source: source, virtualKey: VirtualKey.command, keyDown: false, flags: [])
    }

    public func cancel() {
        lock.lock()
        guard isCommandHeld else {
            lock.unlock()
            return
        }
        let source = ensureEventSourceLocked()
        isCommandHeld = false
        eventSource = nil
        lock.unlock()

        // 在 Command 按住态下发送 Esc 取消原生 Command+Tab 选择，再释放 Command
        postKeyEvent(source: source, virtualKey: VirtualKey.escape, keyDown: true, flags: .maskCommand)
        postKeyEvent(source: source, virtualKey: VirtualKey.escape, keyDown: false, flags: .maskCommand)
        usleep(1000)
        postKeyEvent(source: source, virtualKey: VirtualKey.command, keyDown: false, flags: [])
    }

    public func resetIfNeeded() {
        commit()
    }

    private func ensureEventSourceLocked() -> CGEventSource? {
        if let existing = eventSource {
            return existing
        }
        let created = CGEventSource(stateID: .privateState)
        eventSource = created
        return created
    }

    private func postKeyEvent(
        source: CGEventSource?,
        virtualKey: CGKeyCode,
        keyDown: Bool,
        flags: CGEventFlags
    ) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: keyDown) else {
            return
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventUserData)
        event.post(tap: .cghidEventTap)
    }
}
