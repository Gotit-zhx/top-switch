# Changelog

All notable changes to **TopSwitch** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.2] - 2026-12-05

### Fixed
- **彻底解决与 LinearMouse 等按应用切换配置的鼠标软件冲突导致的方向错乱**：
  - 将 `CGEventTap` 提升至 `.cghidEventTap`（`.headInsertEventTap`）捕获顶部菜单栏原始硬件滚轮事件（普通应用窗口内事件 100% 透传，不影响鼠标软件在应用内的正常工作），避免切换桌面时各应用独立规则改写菜单栏滚动方向与模式；
  - 通过内核字段 `eventSourceUnixProcessID != 0` 识别软件合成的带相位平滑滚轮事件，防止其被误判为触控板而错用触控板方向开关。

## [1.0.1] - 2026-12-05

### Changed
- **统一桌面切换与应用切换滚动方向**：桌面切换与 `⌥ Option` 应用切换共用同一套滚动方向引擎与「反转鼠标滚轮方向 / 反转触控板与手势方向」开关，移除重复方向设置项并精简界面说明文案。
- **底部版本号动态读取**：设置窗口底栏自动读取 `Info.plist` 当前版本号。

### Fixed
- **彻底修复鼠标滚轮方向偶发时左时右的异常**：
  - 将 `CGEventTap` 挂载点调整为 `.tailAppendEventTap`，确保无论是否安装鼠标工具及启动顺序如何，始终消费最终生效的滚动事件；
  - 统一优先读取 `scrollWheelEventPointDeltaAxis1/2` 作为权威滚动位移源，消除快滚与慢滚跨字段正负冲突；
  - 鼠标滚轮与无相位连续滚轮流不再二次乘以 `isDirectionInvertedFromDevice`，彻底根除离散帧与平滑合成帧之间符号反转的问题；
  - 增强离散快滚停手后的机械回弹拦截、微弱水平轴抖动过滤，以及无相位平滑滚轮在 `⌥ Option` 应用切换下的步进防飞跃节流。

## [1.0.0] - 2026-12-05

### Added
- **菜单栏滚动/手势切换桌面**：在任意显示器顶部菜单栏区域滚动鼠标滚轮或进行触控板双指滑动，即可丝滑切换左右桌面（Spaces），原生适配多显示器排列、MacBook 刘海屏与全屏应用空间。
- **按住 `⌥ Option` 滚动切换应用**：在顶部菜单栏按住 `⌥ Option` 滚动，直接调用 macOS 系统原生 `⌘ + Tab` 应用切换器，松开 `⌥` 确认切换、按 `Esc` 取消，并支持原生 `Q`/`H`/点击交互。
- **双设备独立方向反转**：为桌面切换与 `⌥ Option` 应用切换均提供独立的「鼠标滚轮」与「触控板手势」方向反转开关，并智能区分带相位触控板手势与第三方平滑滚轮工具（如 Mos、LinearMouse）派生的无相位事件。
- **边界守卫与防误触保护**：
  - 基于 SkyLight 查询当前显示器空间列表，在最左/最右桌面边界拦截多余切屏热键。
  - 内置跨流合成回声抑制、微弱机械回弹防护、触控板惯性事件过滤、单次手势单屏锁及窗口起手滑入菜单栏防误触。
- **Apple 原生设计界面**：
  - 独立「TopSwitch 设置」窗口采用 macOS 系统设置 `.formStyle(.grouped)` 分组表单与半透明毛玻璃底部栏。
  - 支持隐藏顶部状态栏图标，并通过双击应用、Spotlight 或全局快捷键 `⌃⌥⌘,` 重新唤起设置窗口。
  - 极简原生辅助功能授权窗口，支持自动清理旧签名 TCC 记录并将图标直接拖入系统设置列表一步生效。
  - 原生矢量模板状态栏图标与符合 macOS HIG 网格规范的多分辨率 `AppIcon.icns`。
- **零依赖构建与单元测试**：基于 Swift Package Manager + `Makefile` 构建，无需安装完整 Xcode，内含 18 项核心逻辑单元测试。
