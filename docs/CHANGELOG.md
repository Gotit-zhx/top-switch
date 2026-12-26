# Changelog

All notable changes to **TopSwitch** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.3.5] - 2026-12-27

- 统一使用与同系列应用 DockFlip 共用的持久化代码签名证书（`macOS Plugins Signing`）。从旧版升级至 `v1.3.5` 后需在「系统设置 → 隐私与安全性 → 辅助功能」中重新开启一次权限，此后版本升级将继续自动保留授权。
- 优化本地与 CI 构建签名流程、更新脚本与官网双语文档元数据。

Transitions releases to the shared persistent code-signing certificate (`macOS Plugins Signing`) unified with companion app DockFlip. Existing users updating to `v1.3.5` need to re-enable Accessibility permission once in System Settings; all subsequent updates preserve permissions automatically. Also refines build/signing scripts, CI workflow hygiene, and bilingual documentation metadata.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.3.4] - 2026-12-23

- 拆分核心模块与界面模块，热路径同步统一迁移至 `OSAllocatedUnfairLock` 并启用全目标严格并发检查（`StrictConcurrency`），消除潜在数据竞争。
- 重构设置窗口与权限引导窗口控制器，采用基于 `PreferenceKey` 的分组表单高度自适应，统一设计 Token 并完善高对比度、减弱动态效果及辅助功能标识支持。
- 全面迁移至 Swift Testing 与协议端口依赖注入，强化热路径静态检查、格式化门禁及通用安装包构建校验。

Splits core and UI modules, standardizes hot-path locking on `OSAllocatedUnfairLock` with `StrictConcurrency` across all targets, refactors Settings and onboarding window controllers with `PreferenceKey`-driven auto-sizing and consistent accessibility/display-contrast handling, and migrates tests to Swift Testing with stricter lint and packaging verification.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.3.3] - 2026-12-19

- 修复设置窗口因隐藏页面的尺寸变化而丢失手动高度的问题。原页面重新显示后，窗口会继续随内容缩放。
- 修复恢复默认设置后异常偏好值仍留在本地的问题。互换或重置触发键时，手势识别只读取完整的按键组合。
- 统一切换状态、行内提示和辅助功能提示的冲突判断。旧配置同时存在跳过键冲突和触发键重复时，优先提示跳过键冲突。
- 复用本地化资源和系统快捷键查询逻辑。校验按键时仍读取当前已启用的系统快捷键，找到匹配项后即可停止查询。

Settings now ignores hidden forms and resumes resizing when the same form returns. Resetting preferences clears invalid stored values. Swapping or resetting triggers no longer exposes an intermediate combination to the gesture recognizer. Conflict messages and accessibility hints agree on which trigger is blocked, with bypass taking priority. TopSwitch reuses localization resources and stops checking enabled system shortcuts at the first match.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.3.2] - 2026-12-14

- 修复切换设置分页时过渡动画短暂保留旧表单，导致窗口高度测量与内容变化监听偶尔落回旧页面的问题。

Fixes a tab-transition race where the outgoing form could briefly remain first in the view hierarchy and delay automatic Settings window resizing.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.3.1] - 2026-12-14

- 离散滚轮优先读取原始增量。修复部分鼠标工具转发滚动导致的方向错误、重复切换和手势中断。
- 设置窗口改为按当前页面真实内容高度自动缩放，切换分页或增删例外应用时保持顶部对齐，不再裁剪或留白。
- 精简移除重复的「快捷键」标签页：将「临时跳过切换」与「取消应用切换」并入「切换行为」，将「打开设置的快捷键」移至「通用」，并移除与「恢复默认设置」重复的快捷键重置弹窗。
- 统一「通用」「应用例外」和「关于」的交互逻辑与界面细节，支持直接点击录制全局快捷键（停用时录制自动启用），并为超过 5 项的应用例外列表新增搜索栏。

TopSwitch prefers raw deltas for stepped wheels and handles forwarded scroll events more reliably, reducing wrong directions, duplicate switches and interrupted gestures. The Settings window now resizes automatically to each tab's rendered height, consolidates shortcut controls into Switching and General by removing the redundant Shortcuts tab, unifies layout and shortcut recording with DockFlip, and adds search to App Exceptions when listing more than 5 apps.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.3.0] - 2026-12-13

- 首次运行时先完成授权。打开系统设置后，可用旁边的引导卡添加 TopSwitch。未授权时关闭窗口即退出。
- 菜单栏改用系统菜单。右键可临时暂停或调整应用例外。手势试用与灵敏度设置放在一起。
- 修复触控板与平滑滚轮交替使用时，旧手势可能误触切换或延迟确认的问题。重新启用桌面切换时不再沿用旧位移。
- 在应用切换的首次操作发出前，普通按键和点击保持原样，避免意外触发前台应用的快捷键。

First launch now guides you through granting access in System Settings. Right-click the native menu bar item for timed pauses and app exceptions. Try gestures while adjusting sensitivity. Switching between a trackpad and a smooth-scrolling utility no longer carries over motion or delays selection. Keys pressed before the first app switch is sent retain their original modifiers.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.2.5] - 2026-12-13

- 修复部分设备漏报手势结束后，菜单栏滚动可能长时间无响应的问题。
- 练习区与菜单栏采用相同的滚动计时方式。

Menu bar gestures recover when a device omits a gesture boundary. The practice area now measures scrolling intervals the same way as the menu bar.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.2.4] - 2026-12-13

- 等待辅助功能授权或监听启动失败时逐步降低检查频率。锁屏或睡眠时暂停监听，解锁后保留限时暂停和应用例外。
- 修复启动超时、重复中断和快速暂停恢复时可能残留的后台任务。切换应用结束后及时停止按键检查。

TopSwitch now backs off while waiting for permission or retrying startup. It pauses listeners while locked and stops checking the modifier key when switching ends.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.2.3] - 2026-12-13

- 修复切换应用结束后，监听可能反复停用、导致后台 CPU 占用持续偏高的问题。松键或点击确认不会再被迟到的停用通知撤销。
- 减少普通窗口滚动时的加锁和事件解析，保留菜单栏手势、双路去重和第三方平滑滚动兼容。

Fixes a feedback loop that could keep the CPU busy after app switching. Scrolling in other windows now takes less work. Existing gestures and shortcuts are unchanged.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.2.2] - 2026-12-13

- 从「设置 → 关于」、应用菜单或菜单栏图标的右键菜单进入「关于 TopSwitch」。可查看开发者主页、项目源码，并在 GitHub 上提问、建议功能或报告问题。
- 精简中英文设置与权限引导。快捷键录制和异常提示按需显示，保留隐藏菜单栏图标后重新打开设置的方法。
- 手势试用区按进度显示提示，调整灵敏度后再显示还原操作。简化应用例外和切换检查。
- 更新中英文项目介绍、使用指南和安装说明，增加浅色与深色界面预览。

Open Settings → About to visit the developer’s profile, ask a question, suggest a feature or report a bug. Settings and permission prompts now show shorter, more relevant guidance.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。升级前请退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.2.1] - 2026-12-13

- 菜单栏卡片与 DockFlip 采用相同的布局。锁形图标表示需要授权，感叹号表示需要检查。右键菜单优先显示授权或重试操作，并保留临时暂停与应用例外。
- 通用设置按相同顺序显示语言、登录项、菜单栏和程序坞图标。开启图标开关表示显示，已有的显隐偏好保持不变。等待批准的登录项可以直接取消。
- 首次使用可先试滑。按回车直接打开辅助功能设置，按 Esc 稍后处理。应用不在系统列表时，可以拖入引导窗里的图标或点「+」添加。
- macOS 27 的引导会指向「设备控制和数据访问」。若在成功提示期间撤回权限，窗口会恢复授权说明。
- 调整快捷键录制、应用例外和重置确认。保留现有快捷键，默认使用 `⌃⌥⌘,` 打开设置。

TopSwitch and DockFlip now share the same menu bar controls, General settings and permission guide. Your existing preferences and shortcuts are preserved.

支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。请先退出旧版。Homebrew 用户可运行 `brew upgrade --cask topswitch`。安装包使用项目自签名证书，未经 Apple 公证。

## [1.2.0] - 2026-12-12

**TopSwitch 1.2.0 支持 macOS 13 及更高版本，兼容 Apple Silicon 和 Intel。** 在 macOS 26 及更新系统中，工具栏、弹出层和控件跟随 Liquid Glass。首次打开可以先试滑，再决定是否授权。

TopSwitch 1.2.0 adopts Liquid Glass on macOS 26 and later while keeping support for macOS 13. Try gestures before granting access, pause for a set time, exclude apps and check Spaces on each display.

### Added
- **手势试用**。可从首次引导或「灵敏度与交互」进入。无需授权，在虚线框里模拟切换桌面和应用，观察方向、距离及过滤提示。可在本次设置窗口内撤回两项手感调整，或单独恢复 22 pt 和 250 ms。
- **应用例外**。可从菜单栏添加当前应用，或在设置中一次选择多个应用。例外应用在前台时暂停菜单栏切换，离开后按其余设置恢复。
- **临时暂停**。可选择 5、15、30 或 60 分钟，查看恢复时间或提前结束。重新打开或唤醒后核对截止时间。
- **切换检查**。逐屏查看桌面位置、左右相邻桌面与系统快捷键，按提示添加桌面、检查键盘设置或刷新。检查本身不发送切换按键。
- 新增隔离的交互回放、设置页离屏检查与连续手势耐久测试。耐久测试统计模拟输入下的识别结果和分批耗时。

### Changed
- 设置改用 macOS 原生工具栏、分组表单、分段选择器与 SF Symbols。窗口记住上次查看的页面，在可用屏幕范围内按页调整高度。手动调整大小后尊重用户设置。
- 菜单栏弹出卡片、授权引导与手势试用跟随系统外观。菜单栏图标用滚轮、暂停和提醒三种轮廓表达状态，卡片支持 `⌘ ,` 和 `⌘ Q`。触发键冲突可直接进入快捷键页。
- 更新应用图标与深色、单色模板资源。每种均包含五个逻辑尺寸的 1x 和 2x 图像。[界面预览及验证记录](qa/native-appearance.md)
- 连续手势按起点确定用途。确认、取消或暂停后不再接管旧手势。直接滚动选应用时，自动确认从最后一次主动滑动起算。
- **尊重系统快捷键设置**。不再临时开启用户已关闭的桌面快捷键。无法可靠识别目标屏幕、当前桌面或对应按键时放弃该次请求。
- 授权引导解释权限用途，可稍后处理。打开系统设置时保留已有权限记录。菜单栏和设置页区分主动暂停、例外、监听异常与快捷键冲突，提供相应恢复入口。
- 录制时按 Esc 或离开窗口可放弃更改，单独提供恢复 Esc 的入口。重置前显示影响范围并可取消。恢复全部默认会清空应用例外和临时暂停，保留系统登录项。
- 应用切换期间，普通打字键会取消选择并按原有修饰键放行。保留原生切换栏的导航、退出及隐藏操作。

### Fixed
- 修复命令行构建在新系统上仍显示旧控件的问题。发布前逐架构核对 SDK 与最低系统版本。
- 修复灵敏度滑杆在新辅助功能树上角色和名称不正确的问题，支持朗读实际数值、单位和执行增减操作。
- 修正底层滚动阶段转换、跨屏接缝误触、应用步进阈值和切换会话之间的延迟确认。
- 修复方向偏好重读、暂停后恢复、跳过键冲突及全局热键注册失败覆盖旧设置的问题。
- 处理系统睡眠、用户切换、限时暂停和应用例外叠加的情况，避免解除一个条件时误恢复监听。
- 修正隐藏图标后推荐失效热键的问题。登录项待批准时提供系统设置入口，补全控件名称与减少动态效果支持。

## [1.1.4] - 2026-12-07

### Added
- **应用内手动切换界面语言**：在设置窗口「通用与状态栏」顶部新增「界面语言 / Language」下拉选择，支持「跟随系统」及自动扫描到的所有内置 `.lproj` 语言（当前提供 `English`、`简体中文`，以原生语言名称展示），切换后无需重启立即刷新设置页、侧边栏、状态栏卡片、窗口标题与应用菜单，并持久化保存偏好。

## [1.1.3] - 2026-12-07

### Added
- **原生侧边栏分页设置界面**：将设置窗口重构为左侧毛玻璃侧边栏 + 右侧独立功能页（桌面切换、应用切换、灵敏度与交互、快捷键、通用与状态栏），一屏呈现无需长距离滑动。
- **桌面切换与应用切换完全对称独立控制**：
  - 拆分「桌面切换方向映射」与「应用切换方向映射」为各自独立的 4 项开关与实时预览（老版本配置自动继承迁移）；
  - 新增独立的「启用桌面切换」与「启用应用切换」对称总开关。
- **「快捷键」自定义页面与全维度冲突检测**：
  - 支持自由配置桌面切换触发方式、应用切换触发方式（两者均可设为「无需快捷键」或自定义修饰键，支持一键互换；无键切应用支持停止滚动约 0.85s 自动确认、点击或回车确认）、临时跳过菜单栏切屏修饰键、取消应用切换按键与全局打开设置快捷键，且全部 5 项均支持一键清空；
  - 内置应用内冲突、原生 `⌘+Tab` 保留键、macOS 常见保留热键、SkyLight 动态系统符号热键与 Carbon 全局热键实时占用检测。
- **标准 `.lproj` 多语言架构与英文界面**：
  - 采用 Apple 标准 `en.lproj` / `zh-Hans.lproj` 资源表与自动发现加载器，按系统首选语言自动切换中英文，非中英文系统默认回退英文；未来新增语言只需添加对应 `.lproj/Localizable.strings` 文件，零业务代码改动，单测自动校验多语言 Key 与占位符一致性。

### Changed
- **精简 README**：删除中英文 README 中的静态「界面预览」章节，保留交互式 SVG 演示动画并同步更新说明文档。

## [1.1.2] - 2026-12-07

### Added
- **自定义 Dock 图标显示开关**：在「通用与状态栏」新增「在程序坞中显示图标」开关（默认关闭），可随时在 Dock 中显示或隐藏应用图标。
- **README 交互演示动画与新版截图**：新增桌面切换与 `⌥ Option` 切应用两个纯 CSS 矢量动画，并更新设置窗口、菜单栏卡片与权限引导截图。

### Changed
- **后台性能与资源占用深度优化**：
  - 常驻 `CGEventTap` 仅监听滚轮事件，日常打字与点击零唤醒；`⌥ Option + 滚动` 应用切换交互 Tap 按需启停；
  - 新增非菜单栏滚轮快速放行路径、定时器合并与前台应用切换节流，暂停状态下彻底停用全部 Tap 与定时器；
  - 设置窗口、状态栏弹窗与权限引导窗全部改为懒加载并在关闭后立即释放，Release 构建自动执行 `strip -x` 裁剪符号体积。
- **设置窗口与权限引导精简**：
  - 将「退出 TopSwitch」从底部栏移至「通用与状态栏」，底部栏改为精简的 `TopSwitch vX.Y.Z` 与「恢复默认」；
  - 精简权限引导窗口，移除多余提示文案并收紧窗口高度。
- **文档全面重写**：优化中英文 README、使用指南、Homebrew 指南、安全说明与开发者文档。

### Fixed
- **修复点击状态栏图标拉起后台设置窗口的问题**：弹出状态栏卡片时不再激活其他后台窗口或切换桌面，并防止点击状态栏图标关闭弹窗时瞬间重开。
- **修复版本号兜底显示**：移除设置窗口底部栏旧版本号硬编码兜底，直接读取 `Info.plist` 当前版本。

## [1.1.1] - 2026-12-07

### Fixed
- **彻底修复双实例/锁屏解锁场景下可能引发的系统级键鼠卡死风险**：
  - 将 `CGEventTap` 事件监听迁出主线程，运行在独立高优先级专用线程（`com.topswitch.event-tap`）的 `CFRunLoop` 中，并改用纯 CoreGraphics 字段解析滚轮事件（零 AppKit/NSEvent 跨线程开销），主线程 UI 或系统设置交互再也不会阻塞全系统 HID 输入；
  - 新增启动单实例硬守卫：若已有 TopSwitch 实例运行，二次启动仅通过分布式通知唤起已有实例并立即退出，绝不并发挂钩子或互相重置权限；
  - 移除权限引导窗口弹出时自动在主线程阻塞执行 `tccutil reset Accessibility` 的危险逻辑，改为仅在用户主动点击「打开系统设置」且无其他运行中实例时于后台线程异步清理；
  - 运行中若检测到辅助功能权限被吊销，立即自动卸载全部已挂载的 `CGEventTap` 并恢复权限轮询，绝不在 `WindowServer` 残留失效钩子；睡眠唤醒与锁屏解锁改为延迟 2 秒温和检查，避免与会话切换竞态；
  - 本地构建/打包脚本自动为 `build/` 写入 `.metadata_never_index` 并在打包/安装后清理并注销中间 `.app` 产物，避免系统 App 列表出现重复的 TopSwitch 图标。

## [1.1.0] - 2026-12-07

### Added
- **鼠标与触控板各自独立的上下 / 左右反转开关**：
  - 将方向反转拆分为 4 个独立选项：「鼠标上下滚动反转」「鼠标左右滚动反转」「触控板上下滑动反转」「触控板左右滑动反转」，桌面切换与 `⌥ Option + 滚动` 应用切换按设备与轴向独立生效，并自动兼容迁移旧版配置；
  - 设置窗口顶部方向映射卡片同步实时展示鼠标与触控板各自的上下及左右切换方向。

### Fixed
- **彻底修复打开 Edge 等开启第三方平滑滚动规则的应用时功能失效的问题**：
  - 新增 `EventTapOrderInspector` 与定时/唤醒/切换应用自检机制，在系统睡眠唤醒、会话切回或第三方鼠标工具（如 LinearMouse / Mos）重建并抢占 `.cghidEventTap` 头部后自动恢复监听健康与头插优先级（内置防震荡冷却与自校验）；
  - 新增仅监听滚轮的 `.cgSessionEventTap` 兜底链路与无侵入纳秒时间戳去重，避免直接向 Session 层投递合成平滑滚轮事件时漏接；
  - 为软件合成平滑滚轮增加独立阈值上限与首波惯性单次补触发保护，解决高触控板阈值下轻拨鼠标滚轮无法触发切屏的问题（真实硬件触控板仍严格过滤惯性阶段，避免连切）。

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
