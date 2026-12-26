# TopSwitch 安全与隐私

[中文主页](README.md) · [English](../SECURITY.md) · [文档目录](../README.md) · [使用指南](GUIDE.md) · [常见问题](FAQ.md) · [Homebrew 与校验](HOMEBREW.md)

## 本地运行原则

TopSwitch 仅在你的 Mac 本地运行：

- **不发起网络请求**：不连接远程服务器，不发送使用统计，不自动上传崩溃日志。
- **不记录历史**：不保存键盘输入、滚动轨迹、屏幕图像或应用使用历史。
- **仅响应主动跳转**：仅在你主动点击「设置 → 关于」中的外部链接时，调用默认浏览器打开对应页面。

---

## 辅助功能权限与撤回方式

macOS 要求应用获得**辅助功能**权限后，才能识别菜单栏区域的滚动手势，并触发桌面切换或原生 `⌘Tab` 应用切换。未授权时 TopSwitch 仅显示欢迎窗口，关闭即退出。

- **授权引导阶段**：点击「前往系统设置授权」后，TopSwitch 仅读取系统设置窗口的位置、尺寸与层级，用于将引导卡贴靠在一侧；不截取屏幕像素，关闭引导卡或完成授权后即停止跟踪。
- **撤回权限**：打开「系统设置 → 隐私与安全性 → 辅助功能」（macOS 27 及以上为「设备控制和数据访问」）并关闭 **TopSwitch**。检测到撤权后，TopSwitch 会停止事件监听、关闭设置窗口、隐藏图标并停用全局快捷键。

---

## 系统事件与接口范围

| 功能或状态 | 实际处理的信息 |
| --- | --- |
| 启用菜单栏滚动切换 | 在 HID 与登录会话两层读取滚动位置、位移、手势阶段、修饰键与来源。仅在内存中核对近期事件，以过滤平滑滚动转发重复并执行窗口内起滑防误触。 |
| 原生 `⌘Tab` 切换栏打开期间 | 仅在切换栏显示期间临时监听修饰键变化、按键与鼠标左键以完成选择、确认或取消；会话结束即移除监听。 |
| 录制设置快捷键 | 仅在录制期间接收本应用内的按键与鼠标事件，结束即停止。 |
| 菜单栏菜单 | 使用 macOS 原生 `NSMenu`，不额外安装外部点击监听。 |
| 前台应用切换（应用例外） | 仅读取当前前台应用的名称与标识以更新切换状态和菜单项，不记录使用历史。 |
| 灵敏度手势试用 | 仅在试用区内本地模拟切换，不向系统发送切换指令。 |
| **复制诊断摘要** | 仅将版本、监听状态、切换选项与例外数量写入剪贴板，不读取原有剪贴板内容，也不会上传。 |
| 已暂停、命中例外或两项均关闭 | 立即停用切换监听并取消未完成的选择（已启用的设置热键仍可用）。选择「退出 TopSwitch」可彻底退出进程。 |

> 原生 `⌘Tab` 切换栏打开期间，按 `W`、`S` 等普通字母键会取消选择并原样放行；在切换栏内按 `Q`（退出）或 `H`（隐藏）属于 macOS 原生行为。

---

## 本地存储的数据

所有持久化数据仅保存在你的 Mac 本地：

- **偏好设置**（`~/Library/Preferences/com.topswitch.app.plist`）：切换方向、滑动阈值、滚轮间隔、快捷键、图标显隐、界面语言及上次打开的设置页签（灵敏度撤回记录仅在窗口打开期间存于内存）。
- **应用例外**：仅保存列表模式以及你添加的应用名称与标识，不保存路径或使用历史。
- **临时暂停**：仅保存一个截止时间戳以便睡眠或重启后核对；到期或提前恢复后清除。
- **重置与登录项**：「恢复默认设置…」清空偏好、应用例外并结束临时暂停，不改动系统登录项与辅助功能权限。

> [!NOTE]
> **系统快捷键与切换检查**：「切换检查」按显示器只读查询桌面索引、总数与当前启用的左右切桌面快捷键，刷新时不发送按键也不修改系统设置。TopSwitch 不会自动开启已关闭的系统快捷键，并在无法确认屏幕或桌面状态时放弃本次切换。

<details>
<summary>源码审计索引</summary>

- 欢迎页与引导定位：[`PermissionOnboardingController.swift`](../../Sources/TopSwitchApp/PermissionOnboardingController.swift)、[`PermissionGuide.swift`](../../Sources/TopSwitchApp/PermissionGuide.swift)
- 生命周期、菜单栏与关于页：[`AppDelegate.swift`](../../Sources/TopSwitchApp/AppDelegate.swift)、[`StatusMenuController.swift`](../../Sources/TopSwitchApp/StatusMenuController.swift)、[`AboutView.swift`](../../Sources/TopSwitchApp/AboutView.swift)
- 滚动监听、手势试用与切换执行：[`EventTapService.swift`](../../Sources/TopSwitchCore/EventTapService.swift)、[`ScrollGestureRecognizer.swift`](../../Sources/TopSwitchCore/ScrollGestureRecognizer.swift)、[`GesturePreview.swift`](../../Sources/TopSwitchApp/GesturePreview.swift)、[`SpaceSwitcher.swift`](../../Sources/TopSwitchCore/SpaceSwitcher.swift)、[`NativeAppSwitcher.swift`](../../Sources/TopSwitchCore/NativeAppSwitcher.swift)、[`SwitchingChecks.swift`](../../Sources/TopSwitchApp/SwitchingChecks.swift)
- 快捷键与录制：[`Shortcuts.swift`](../../Sources/TopSwitchCore/Shortcuts.swift)、[`GlobalHotKeyMonitor.swift`](../../Sources/TopSwitchApp/GlobalHotKeyMonitor.swift)、[`ShortcutRecorderComponents.swift`](../../Sources/TopSwitchApp/ShortcutRecorderComponents.swift)
- 本地存储、应用例外与定时暂停：[`Models.swift`](../../Sources/TopSwitchCore/Models.swift)、[`SettingsWindowView.swift`](../../Sources/TopSwitchApp/SettingsWindowView.swift)、[`AppExclusions.swift`](../../Sources/TopSwitchApp/AppExclusions.swift)、[`SwitchingSession.swift`](../../Sources/TopSwitchApp/SwitchingSession.swift)、[`LaunchAtLoginManager.swift`](../../Sources/TopSwitchApp/LaunchAtLoginManager.swift)

</details>

---

## 反馈与安全漏洞报告

- **日常问题与反馈**：通过「设置 → 关于 → 反馈」或 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 提交。提交前请遮盖截图中的用户名、个人路径与文档内容，避免粘贴原始系统日志。
- **安全漏洞**：请勿在公开 Issue 中披露安全漏洞，通过 [GitHub Security Advisories](https://github.com/Gotit-zhx/top-switch/security/advisories/new) 私密报告。
