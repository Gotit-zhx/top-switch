# TopSwitch 的安全与隐私

[返回项目主页](../README.md) · [使用指南](GUIDE.md) · [安装与校验](HOMEBREW.md) · [更新日志](CHANGELOG.md)

**一句话先说清楚**：TopSwitch **完全在你的 Mac 本地运行**，不联网、不发统计、不报崩溃，也不会保存你的打字内容、滚动轨迹、屏幕图像或应用使用历史。

打开[「关于」页面](../Sources/TopSwitch/AboutView.swift)不会向任何服务器发请求；只有当你主动点按开发者主页、GitHub 仓库或反馈链接时，才会用默认浏览器打开 GitHub。程序绝不会自动上传反馈、日志或本地偏好文件。

---

## 为什么需要辅助功能权限？如何随时撤回？

TopSwitch 需要辅助功能权限来识别菜单栏滚动并触发桌面或应用切换。未授权时只显示欢迎窗口，关闭该窗口会退出应用。

点「前往系统设置授权」后，[授权引导](../Sources/TopSwitch/PermissionOnboardingController.swift)只用窗口所属进程、编号、层级、可见性、位置和尺寸等元数据，用于把指引卡放在系统设置旁边。定位过程不截取屏幕内容。关闭指引卡或完成授权后停止跟踪。权限开关由你在系统设置中操作。

**撤销权限**时，打开「系统设置 → 隐私与安全性」，在「设备控制和数据访问」（macOS 27 及以上）或「辅助功能」（较早版本）中关闭 TopSwitch。检测到撤权后，TopSwitch 会停止监听，关闭设置窗口，隐藏菜单栏和程序坞图标，停用全局快捷键并回到授权引导。

---

## 输入事件的使用范围

| 使用场景 | 程序实际处理的信息 |
| --- | --- |
| 菜单栏切换已启用 | [全局滚动监听](../Sources/TopSwitchCore/EventTapService.swift)读取滚动位置、位移、手势阶段、修饰键及来源；为了判断手势是否从窗口内起滑（防误触），也会观察菜单栏外的滚动起点 |
| 使用原生 `⌘Tab` 切换栏 | 仅在切换栏打开期间，临时监听修饰键变化、按键和鼠标左键事件以完成选择、确认或取消；会话一结束立刻关闭该监听 |
| 设置全局快捷键 | [设置热键](../Sources/TopSwitch/GlobalHotKeyMonitor.swift)通过系统注册；[录制器](../Sources/TopSwitch/ShortcutRecorderComponents.swift)仅在录制期间接收本应用内的按键与鼠标事件，录制结束立刻移除 |
| 点按菜单栏图标 | [标准菜单](../Sources/TopSwitch/AppDelegate.swift)由 macOS 处理导航和收起。TopSwitch 不会为了关闭菜单另行监听外部点击 |
| 切换前台应用 | [应用例外](../Sources/TopSwitch/AppExclusions.swift)根据前台应用的名称和标识更新切换状态及菜单选项。打开 TopSwitch 自己的窗口时仍保留上一个外部应用 |
| 在「灵敏度」中试滑 | [手势试用](../Sources/TopSwitch/GesturePreview.swift)只在试用区内模拟切换，不向系统发送切换指令 |
| 选择「复制诊断摘要」 | 把版本、监听状态、切换选项和列表内应用数量等信息写入系统剪贴板，不读取原有内容，也不自动上传 |
| 暂停、命中应用例外或两项切换全关 | 立即停用切换事件监听并取消未完成的选择（已启用的设置热键仍可用）。想完全退出进程，选「退出 TopSwitch」即可 |

> 切换栏打开期间，按 `W`、`S` 等普通字母键会自动取消选择并原样放行按键，不会主动替你添加 `⌘`（手里还按着的实体修饰键仍会随按键传递）。另外原生切换栏里按 **`Q` 会退出所选应用，`H` 会隐藏所选应用**，属于 macOS 系统自带行为。

---

## 电脑本地存了哪些数据？

TopSwitch **不保存键入内容、滚动轨迹、屏幕图像或应用使用历史**。本地仅存储你主动设置的选项：

- **偏好设置**：通过系统偏好保存在本机（见 [Models.swift](../Sources/TopSwitchCore/Models.swift)），包含方向、滑动阈值、滚轮间隔、快捷键、图标和语言等，以及[设置窗口](../Sources/TopSwitch/SettingsWindowView.swift)上次停留的页签 `topswitch.selectedSettingsPane`（灵敏度「撤回调整」记录仅在当前窗口打开期间暂存）。
- [**应用例外**](../Sources/TopSwitch/AppExclusions.swift)仅在内存中暂存当前外部应用的名称和标识。写入偏好的是所选的列表模式，以及你主动加入列表的应用名称和标识。不会保存完整路径或切换历史。
- **临时暂停**：[SwitchingSession.swift](../Sources/TopSwitch/SwitchingSession.swift) 仅记一个截止时间，供重启或睡眠醒来后核对；到期或提前恢复后自动清除。
- **重置与登录项**：「恢复默认设置…」会清空应用例外并结束临时暂停，但不会动由 [macOS 登录项服务](../Sources/TopSwitch/LaunchAtLoginManager.swift)管理的开机自启和系统权限。

---

## 切换检查与系统接口说明

[切换检查](../Sources/TopSwitch/SwitchingChecks.swift)按显示器读取桌面位置、数量和系统左右切换快捷键。点「刷新」只会重新读取数据，不会发送切换按键或修改系统配置。

[桌面切换器](../Sources/TopSwitchCore/SpaceSwitcher.swift)和[快捷键冲突检测](../Sources/TopSwitchCore/Shortcuts.swift)通过动态加载 SkyLight 私有框架查询系统符号热键与桌面列表。程序尊重你本机的系统设置，绝不会擅自开启已关闭的系统快捷键，也不会在绑定缺失时盲猜默认键；每次实际切换前都会复核目标屏幕、当前桌面和相邻桌面，拿不准时宁可放弃本次请求也不乱切。

---

## 反馈与安全漏洞报告

- 日常提问、功能建议和一般问题可以通过「设置 → 关于 → 反馈」或 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 提交。公开提交前请遮盖截图里的账户名、个人路径、文档内容或不愿公开的应用名，不要附原始系统日志或完整偏好文件。
- **怀疑存在安全漏洞**：**请不要把复现细节发到公开 Issue**。请直接通过本仓库的 [GitHub Security 私密漏洞报告入口](https://github.com/Gotit-zhx/top-switch/security/advisories/new) 提交，维护者会私下与你跟进处理。
