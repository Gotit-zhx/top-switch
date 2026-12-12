
// 仅追加到测试副本的录制器源文件，复用真实私有处理函数。事件不进入系统队列。
extension ShortcutRecorderController {
    func replayLocalKey(_ code: UInt16, flags: NSEvent.ModifierFlags = [], type: NSEvent.EventType = .keyDown) -> Bool {
        guard let event = NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: flags, timestamp: 1, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
        ) else { return false }
        return handleLocalEvent(event) == nil
    }
}
