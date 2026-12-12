import Carbon.HIToolbox
import Foundation
import TopSwitchCore

/// 全局快捷键监听器（支持自定义组合键与动态重注册，用于随时唤起独立设置窗口）
final class GlobalHotKeyMonitor {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var registeredCombo: KeyCombo?
    private let onTrigger: () -> Void

    private static let signature: OSType = 0x5453_5748 // 'TSWH'
    private var registrationID: UInt32 = 0

    init(onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
    }

    deinit {
        stop()
    }

    /// 启动并注册指定全局快捷键，返回是否注册成功（若被其他应用/系统占用则返回 false）
    @discardableResult
    func start(hotKey: KeyCombo) -> Bool {
        if hotKeyRef != nil, registeredCombo == hotKey {
            return true
        }
        guard eventHandlerRef != nil || installHandler() else { return false }

        // 新组合注册成功后再释放旧组合。失败时旧键仍然可用，录制器也不会覆盖偏好。
        let nextID = registrationID &+ 1
        var nextRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotKey.keyCode, hotKey.modifiers.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: nextID),
            GetApplicationEventTarget(), 0, &nextRef
        )
        guard status == noErr, let nextRef else { return false }
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        registrationID = nextID
        hotKeyRef = nextRef
        registeredCombo = hotKey
        return true
    }

    private func installHandler() -> Bool {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let handler: EventHandlerUPP = { _, event, userData in
            guard let event = event, let userData = userData else {
                return noErr
            }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if status == noErr,
               hotKeyID.signature == GlobalHotKeyMonitor.signature {
                let monitor = Unmanaged<GlobalHotKeyMonitor>.fromOpaque(userData).takeUnretainedValue()
                let id = hotKeyID.id
                DispatchQueue.main.async {
                    guard monitor.registrationID == id, monitor.hotKeyRef != nil else { return }
                    monitor.onTrigger()
                }
            }
            return noErr
        }

        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            handler,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
        guard installStatus == noErr else {
            eventHandlerRef = nil
            return false
        }

        return true
    }

    func stop() {
        if let hotKeyRef = hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef = eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        registeredCombo = nil
    }
}
