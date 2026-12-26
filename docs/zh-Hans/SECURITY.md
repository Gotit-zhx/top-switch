# TopSwitch 的安全与隐私

[中文主页](README.md) · [English](../SECURITY.md) · [文档目录](../README.md) · [使用指南](GUIDE.md) · [常见问题](FAQ.md) · [Homebrew 与校验](HOMEBREW.md)

## 核心承诺

TopSwitch **完全在你的 Mac 本地运行**：

- **零联网**：不连接任何远程服务器，不发送使用统计，不自动上报崩溃日志。
- **不记录历史**：不保存你的打字内容、滚动轨迹、屏幕图像或应用使用历史。
- **按需访问**：只有当你主动点按「设置 → 关于」中的开发者主页、GitHub 仓库或反馈链接时，才会调用默认浏览器打开对应网页。

---

## 为什么需要辅助功能权限？如何撤回？

macOS 规定，只有获得**辅助功能**权限，应用才能识别菜单栏区域的滚动手势，并触发系统切换桌面或切换应用。未授权时 TopSwitch 仅显示欢迎窗口，关闭即退出。

- **授权引导阶段**：点击「前往系统设置授权」后，TopSwitch 仅读取系统设置窗口的位置、尺寸和层级，用来把引导卡贴在系统设置旁边，不截取屏幕画面；关闭引导卡或完成授权后立即停止跟踪。
- **随时撤回权限**：打开「系统设置 → 隐私与安全性」→「辅助功能」（macOS 27 及以上为「设备控制和数据访问」），关闭 **TopSwitch** 即可。检测到撤权后，TopSwitch 会立刻停止监听、关闭设置窗口、隐藏图标并停用全局快捷键。

---

## 系统事件的使用范围

| 使用场景 | TopSwitch 实际处理的信息 |
| --- | --- |
| 菜单栏滚动切换已启用 | 在 HID 与登录会话两层读取滚动位置、位移、手势阶段、修饰键及来源。只在内存中核对近期事件，过滤重复投递并区分不同来源的滚动。为避免误触，也会判断手势是否从窗口内开始。 |
| 使用原生 `⌘Tab` 切换栏 | 仅在切换栏打开期间，临时监听修饰键变化、按键与鼠标左键以完成选择、确认或取消；会话结束立刻关闭监听。 |
| 录制设置快捷键 | 仅在录制期间接收本应用内的按键与鼠标事件，录制结束立刻移除。 |
| 点按菜单栏图标 | 使用 macOS 原生菜单，由系统处理导航与关闭，不会额外监听外部点击。 |
| 切换前台应用（应用例外） | 仅根据当前前台应用的名称和标识更新切换状态与菜单选项，不记录切换历史。 |
| 在「灵敏度」中试滑 | 仅在试用区内模拟切换，不向系统发送真实切换指令。 |
| 选择「复制诊断摘要」 | 仅将版本、监听状态、切换选项和列表内应用数量写入剪贴板，不读取你原有的剪贴板内容，也不会自动上传。 |
| 暂停、命中应用例外或两项切换全关 | 立即停用切换事件监听并取消未完成的选择（已启用的设置热键仍可用）。如需彻底退出进程，选择「退出 TopSwitch」。 |

> 切换栏打开期间，按 `W`、`S` 等普通字母键会自动取消选择并原样放行按键；原生切换栏里按 **`Q` 退出、`H` 隐藏**属于 macOS 系统自带行为。

---

## 本地存储的数据

所有数据均仅保存在你的 Mac 本地，绝不上传：

- **偏好设置**：切换方向、滑动阈值、滚轮间隔、快捷键、图标显隐、界面语言以及设置窗口上次停留的页签（灵敏度「撤回调整」记录仅在当前窗口打开期间暂存）。
- **应用例外**：仅写入你选择的列表模式，以及主动加入列表的应用名称和标识，不保存完整路径或应用使用历史。
- **临时暂停**：仅记录一个截止时间，供重启或睡眠醒来后核对；到期或提前恢复后自动清除。
- **重置与登录项**：「恢复默认设置…」会清空应用例外并结束临时暂停，但不会改动系统管理的登录项与辅助功能权限。

> [!NOTE]
> **系统快捷键与兼容性说明**：「切换检查」按显示器只读获取桌面位置、总数与系统左右切换快捷键，刷新时不会发送切换按键或修改系统配置。TopSwitch 尊重你本机的系统设置，绝不会擅自开启已关闭的系统快捷键；每次实际切换前都会复核目标屏幕与相邻桌面，定位不稳时宁可放弃本次请求也不乱切。

<details>
<summary>源码核查位置（供审计参考）</summary>

- 欢迎页与引导定位：[`PermissionOnboardingController.swift`](../../Sources/TopSwitchApp/PermissionOnboardingController.swift)、[`PermissionGuide.swift`](../../Sources/TopSwitchApp/PermissionGuide.swift)
- 菜单栏与关于页：[`AppDelegate.swift`](../../Sources/TopSwitchApp/AppDelegate.swift)、[`StatusMenuController.swift`](../../Sources/TopSwitchApp/StatusMenuController.swift)、[`AboutView.swift`](../../Sources/TopSwitchApp/AboutView.swift)
- 滚动监听、手势试用与桌面切换：[`EventTapService.swift`](../../Sources/TopSwitchCore/EventTapService.swift)、[`ScrollGestureRecognizer.swift`](../../Sources/TopSwitchCore/ScrollGestureRecognizer.swift)、[`GesturePreview.swift`](../../Sources/TopSwitchApp/GesturePreview.swift)、[`SpaceSwitcher.swift`](../../Sources/TopSwitchCore/SpaceSwitcher.swift)、[`NativeAppSwitcher.swift`](../../Sources/TopSwitchCore/NativeAppSwitcher.swift)、[`SwitchingChecks.swift`](../../Sources/TopSwitchApp/SwitchingChecks.swift)
- 快捷键与录制：[`Shortcuts.swift`](../../Sources/TopSwitchCore/Shortcuts.swift)、[`GlobalHotKeyMonitor.swift`](../../Sources/TopSwitchApp/GlobalHotKeyMonitor.swift)、[`ShortcutRecorderComponents.swift`](../../Sources/TopSwitchApp/ShortcutRecorderComponents.swift)
- 本地偏好、应用例外与定时暂停：[`Models.swift`](../../Sources/TopSwitchCore/Models.swift)、[`SettingsWindowView.swift`](../../Sources/TopSwitchApp/SettingsWindowView.swift)、[`AppExclusions.swift`](../../Sources/TopSwitchApp/AppExclusions.swift)、[`SwitchingSession.swift`](../../Sources/TopSwitchApp/SwitchingSession.swift)、[`LaunchAtLoginManager.swift`](../../Sources/TopSwitchApp/LaunchAtLoginManager.swift)

</details>

---

## 反馈与安全漏洞报告

- **日常问题与建议**：请通过「设置 → 关于 → 反馈」或 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 提交。公开提交前请遮盖截图里的账户名、个人路径或文档内容，不要附上完整偏好文件或原始系统日志。
- **安全漏洞**：**请勿将复现细节发到公开 Issue**。请通过本仓库的 [GitHub Security 私密漏洞报告入口](https://github.com/Gotit-zhx/top-switch/security/advisories/new) 联系维护者。
