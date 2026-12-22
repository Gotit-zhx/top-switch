import Carbon.HIToolbox
import Foundation
import TopSwitchCore

/// 全局快捷键注册抽象协议（支持单元测试注入，避免向 Carbon 注册真实系统热键）
@MainActor
protocol HotKeyRegistering: AnyObject {
    @discardableResult
    func start(hotKey: KeyCombo) -> Bool
    func stop()
}

/// 独立管理 Carbon 句柄生命周期，确保 `@MainActor` 监控器析构期零并发告警且句柄必定释放。
private final class CarbonHotKeyHandles: @unchecked Sendable {
    var hotKeyRef: EventHotKeyRef?
    var eventHandlerRef: EventHandlerRef?

    deinit {
        clearAll()
    }

    func clearHotKey() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    func clearHandler() {
        if let ref = eventHandlerRef {
            RemoveEventHandler(ref)
            eventHandlerRef = nil
        }
    }

    func clearAll() {
        clearHotKey()
        clearHandler()
    }
}

/// 全局快捷键监听器（支持自定义组合键与动态重注册，用于随时唤起独立设置窗口）
@MainActor
final class GlobalHotKeyMonitor: HotKeyRegistering {
    private let handles = CarbonHotKeyHandles()
    private var registeredCombo: KeyCombo?
    private let onTrigger: @MainActor () -> Void
    private var registrationID: UInt32 = 0

    init(onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
    }

    /// 启动并注册指定全局快捷键，返回是否注册成功（若被其他应用/系统占用则返回 false）
    @discardableResult
    func start(hotKey: KeyCombo) -> Bool {
        if handles.hotKeyRef != nil, registeredCombo == hotKey {
            return true
        }
        let installedFreshHandler = handles.eventHandlerRef == nil
        if installedFreshHandler && !installHandler() {
            return false
        }

        // 新组合注册成功后再释放旧组合。失败时旧键仍然可用，录制器也不会覆盖偏好。
        let nextID = registrationID &+ 1
        var nextRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotKey.keyCode,
            hotKey.modifiers.carbonModifiers,
            EventHotKeyID(signature: TopSwitchConstants.hotKeySignature, id: nextID),
            GetApplicationEventTarget(),
            0,
            &nextRef
        )
        guard status == noErr, let nextRef else {
            TopSwitchLog.lifecycle.warning(
                "RegisterEventHotKey failed with status \(status, privacy: .public) for keyCode=\(hotKey.keyCode, privacy: .public)"
            )
            // 首次注册失败且无旧热键时立即卸载事件处理器，避免残留空处理器。
            if installedFreshHandler && handles.hotKeyRef == nil {
                handles.clearHandler()
            }
            return false
        }

        handles.clearHotKey()
        registrationID = nextID
        handles.hotKeyRef = nextRef
        registeredCombo = hotKey
        return true
    }

    func stop() {
        handles.clearAll()
        registeredCombo = nil
    }

    private func installHandler() -> Bool {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let handler: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return noErr }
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
            if status == noErr, hotKeyID.signature == TopSwitchConstants.hotKeySignature {
                let monitor = Unmanaged<GlobalHotKeyMonitor>.fromOpaque(userData).takeUnretainedValue()
                let id = hotKeyID.id
                DispatchQueue.main.async { [weak monitor] in
                    MainActor.assumeIsolated {
                        guard let monitor, monitor.registrationID == id, monitor.handles.hotKeyRef != nil else {
                            return
                        }
                        monitor.onTrigger()
                    }
                }
            }
            return noErr
        }

        var installedRef: EventHandlerRef?
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            handler,
            1,
            &eventType,
            userData,
            &installedRef
        )
        guard installStatus == noErr, let installedRef else {
            TopSwitchLog.lifecycle.error("InstallEventHandler failed with status \(installStatus, privacy: .public)")
            handles.eventHandlerRef = nil
            return false
        }

        handles.eventHandlerRef = installedRef
        return true
    }
}
