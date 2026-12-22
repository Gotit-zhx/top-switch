import CoreGraphics
import Foundation

/// TopSwitch 全模块共享常量（单一数据源）
public enum TopSwitchConstants {
    /// 合成键盘事件标记（'TSWH'），供 EventTap 放行自身合成事件
    public static let syntheticEventUserData: Int64 = 0x5453_5748
    /// Carbon 全局热键签名（'TSWH'）
    public static let hotKeySignature: OSType = 0x5453_5748
    /// 滚动增量非零判定阈值
    public static let scrollDeltaEpsilon: Double = 0.0001
}

/// Carbon `RegisterEventHotKey` 修饰键位掩码（单一数据源）
public enum CarbonModifierMask {
    /// Command 键位掩码（cmdKey）
    public static let command: UInt32 = 256
    /// Shift 键位掩码（shiftKey）
    public static let shift: UInt32 = 512
    /// Option 键位掩码（optionKey）
    public static let option: UInt32 = 2048
    /// Control 键位掩码（controlKey）
    public static let control: UInt32 = 4096
}

/// macOS SkyLight 符号热键编号（单一数据源）
public enum SymbolicHotKeyID {
    /// 全屏截图存文件
    public static let screenToFile: Int32 = 28
    /// 区域截图存文件
    public static let areaToFile: Int32 = 29
    /// 全屏截图到剪贴板
    public static let screenToClipboard: Int32 = 30
    /// 区域截图到剪贴板
    public static let areaToClipboard: Int32 = 31
    /// 切换上一个输入法
    public static let previousInputSource: Int32 = 60
    /// 切换下一个输入法
    public static let nextInputSource: Int32 = 61
    /// 聚焦搜索
    public static let spotlight: Int32 = 64
    /// 访达搜索窗口
    public static let finderSearch: Int32 = 65
    /// 向左移动一个桌面空间
    public static let moveLeftASpace: Int32 = 79
    /// 向右移动一个桌面空间
    public static let moveRightASpace: Int32 = 81
    /// 截屏与录屏选项
    public static let screenshotOptions: Int32 = 184
}

/// ANSI 虚拟键码常量（单一数据源，消除跨文件硬编码与十六进制/十进制混用）
public enum VirtualKeyCode {
    /// ANSI A
    public static let ansiA: UInt32 = 0x00
    /// ANSI S
    public static let ansiS: UInt32 = 0x01
    /// ANSI H
    public static let ansiH: UInt32 = 0x04
    /// ANSI Z
    public static let ansiZ: UInt32 = 0x06
    /// ANSI X
    public static let ansiX: UInt32 = 0x07
    /// ANSI C
    public static let ansiC: UInt32 = 0x08
    /// ANSI V
    public static let ansiV: UInt32 = 0x09
    /// ANSI Q
    public static let ansiQ: UInt32 = 0x0C
    /// ANSI W
    public static let ansiW: UInt32 = 0x0D
    /// ANSI 3
    public static let ansi3: UInt32 = 0x14
    /// ANSI 4
    public static let ansi4: UInt32 = 0x15
    /// ANSI 5
    public static let ansi5: UInt32 = 0x17
    /// ANSI Left Bracket (`[`)
    public static let ansiLeftBracket: UInt32 = 0x21
    /// Return 键
    public static let returnKey: UInt32 = 0x24
    /// ANSI Comma (`,`)
    public static let ansiComma: UInt32 = 0x2B
    /// ANSI M
    public static let ansiM: UInt32 = 0x2E
    /// Tab 键
    public static let tab: UInt32 = 0x30
    /// 空格键
    public static let space: UInt32 = 0x31
    /// Grave (`\``) 键
    public static let grave: UInt32 = 0x32
    /// Delete / Backspace 键
    public static let delete: UInt32 = 0x33
    /// Escape 键
    public static let escape: UInt32 = 0x35
    /// 右 Command 键
    public static let rightCommand: UInt32 = 0x36
    /// 左 Command 键
    public static let leftCommand: UInt32 = 0x37
    /// 左 Shift 键
    public static let leftShift: UInt32 = 0x38
    /// Caps Lock 键
    public static let capsLock: UInt32 = 0x39
    /// 左 Option 键
    public static let leftOption: UInt32 = 0x3A
    /// 左 Control 键
    public static let leftControl: UInt32 = 0x3B
    /// 右 Shift 键
    public static let rightShift: UInt32 = 0x3C
    /// 右 Option 键
    public static let rightOption: UInt32 = 0x3D
    /// 右 Control 键
    public static let rightControl: UInt32 = 0x3E
    /// Fn 键
    public static let function: UInt32 = 0x3F
    /// 小键盘 Enter 键
    public static let keypadEnter: UInt32 = 0x4C
    /// Forward Delete 键
    public static let forwardDelete: UInt32 = 0x75
    /// 左方向键
    public static let leftArrow: UInt32 = 0x7B
    /// 右方向键
    public static let rightArrow: UInt32 = 0x7C
    /// 下方向键
    public static let downArrow: UInt32 = 0x7D
    /// 上方向键
    public static let upArrow: UInt32 = 0x7E

    /// 合法虚拟键码最大值
    public static let maxValidKeyCode: UInt32 = 0x7F
    /// SkyLight 未绑定热键哨兵值
    public static let invalidKeyCode: UInt16 = 0xFFFF
    /// 方向键 CGKeyCode 闭合范围
    public static let arrowKeyRange: ClosedRange<CGKeyCode> = CGKeyCode(leftArrow)...CGKeyCode(upArrow)

    /// 确认应用切换的按键（Return / Keypad Enter）
    public static let confirmKeyCodes: Set<Int64> = [
        Int64(returnKey),
        Int64(keypadEnter)
    ]

    /// 原生 ⌘+Tab 切换栏可接收的导航、隐藏与退出键码
    public static let nativeAppSwitcherKeys: Set<Int64> = [
        Int64(ansiH),
        Int64(ansiQ),
        Int64(returnKey),
        Int64(tab),
        Int64(space),
        Int64(grave),
        Int64(escape),
        Int64(keypadEnter),
        Int64(leftArrow),
        Int64(rightArrow),
        Int64(downArrow),
        Int64(upArrow)
    ]
}
