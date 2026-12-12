# TopSwitch 的安全与隐私

[返回项目主页](../README.md) · [使用指南](GUIDE.md) · [安装与校验](HOMEBREW.md) · [更新日志](CHANGELOG.md)

**一句话先说清楚**：TopSwitch **完全在你的 Mac 本地运行**，不联网、不发统计、不报崩溃，也不会保存你的打字内容、滚动轨迹、屏幕图像或应用使用历史。

打开[「关于」页面](../Sources/TopSwitch/AboutView.swift)不会向任何服务器发请求；只有当你主动点按开发者主页、GitHub 仓库或反馈链接时，才会用默认浏览器打开 GitHub。程序绝不会自动上传反馈、日志或本地偏好文件。

---

## 为什么需要辅助功能权限？如何随时撤回？

macOS 规定，软件要想识别你在顶部菜单栏的滚动手势，并向系统触发桌面切换或应用切换快捷键，就必须经过系统辅助功能授权。

- 首次打开时，你完全可以先点「无需授权，先试试手势」，或者按 `Esc` 选「稍后再说」，没有任何强制拦截。[手势试用](../Sources/TopSwitch/GesturePreview.swift)使用独立的本地识别器，只算试滑框里的方向、距离和次数，不会向系统发任何切换指令。
- 点「打开系统设置」后，开关完全由你控制。[引导窗口](../Sources/TopSwitch/PermissionOnboardingController.swift)只会在屏幕空间够用时顺手挪到系统设置窗口旁边方便对照，不会改动或重置你已有的系统授权。
- **随时撤回**：去「系统设置 → 隐私与安全 → 设备控制和数据访问」（较早系统在「隐私与安全性 → 辅助功能」）关掉 TopSwitch 开关即可。检测到撤权后，TopSwitch 会立即停掉全局切换监听。

---

## 输入事件的使用范围

如果你好奇开启权限后程序到底会接触哪些系统事件，下面是完整清单（可随时对照开源代码核查）：

| 使用场景 | 程序实际处理的信息 |
| --- | --- |
| 菜单栏切换已启用 | [全局滚动监听](../Sources/TopSwitchCore/EventTapService.swift)读取滚动位置、位移、手势阶段、修饰键及来源；为了判断手势是否从窗口内起滑（防误触），也会观察菜单栏外的滚动起点 |
| 使用原生 `⌘Tab` 切换栏 | 仅在切换栏打开期间，临时监听修饰键变化、按键和鼠标左键事件以完成选择、确认或取消；会话一结束立刻关闭该监听 |
| 设置全局快捷键 | [设置热键](../Sources/TopSwitch/GlobalHotKeyMonitor.swift)通过系统注册；[录制器](../Sources/TopSwitch/ShortcutRecorderComponents.swift)仅在录制期间接收本应用内的按键与鼠标事件，录制结束立刻移除 |
| 打开菜单栏卡片 | [卡片](../Sources/TopSwitch/AppDelegate.swift)临时接收外部左右键点击通知，以便点空白处关闭卡片；卡片关闭后移除监听 |
| 暂停、命中应用例外或两项切换全关 | 立即停用切换事件监听并取消未完成的选择（已启用的设置热键仍可用）。想完全退出进程，选「退出 TopSwitch」即可 |

> 切换栏打开期间，按 `W`、`S` 等普通字母键会自动取消选择并原样放行按键，不会主动替你添加 `⌘`（手里还按着的实体修饰键仍会随按键传递）。另外原生切换栏里按 **`Q` 会退出所选应用，`H` 会隐藏所选应用**，属于 macOS 系统自带行为。

---

## 电脑本地存了哪些数据？

TopSwitch **不保存键入内容、滚动轨迹、屏幕图像或应用使用历史**。本地仅存储你主动设置的选项：

- **偏好设置**：通过系统偏好保存在本机（见 [Models.swift](../Sources/TopSwitchCore/Models.swift)），包含方向、滑动阈值、滚轮间隔、快捷键、图标和语言等，以及[设置窗口](../Sources/TopSwitch/SettingsWindowView.swift)上次停留的页签 `topswitch.selectedSettingsPane`（灵敏度「撤回调整」记录仅在当前窗口打开期间暂存）。
- **应用例外**：[AppExclusions.swift](../Sources/TopSwitch/AppExclusions.swift) 仅在内存中暂存最近使用过的外部应用名和标识以方便勾选；真正写入偏好的只有你主动加入例外列表的应用名称和标识，不保存完整路径或切换历史。
- **临时暂停**：[SwitchingSession.swift](../Sources/TopSwitch/SwitchingSession.swift) 仅记一个截止时间，供重启或睡眠醒来后核对；到期或提前恢复后自动清除。
- **重置与登录项**：「恢复默认设置…」会清空应用例外并结束临时暂停，但不会动由 [macOS 登录项服务](../Sources/TopSwitch/LaunchAtLoginManager.swift)管理的开机自启和系统权限。

---

## 切换检查与系统接口说明

[切换检查](../Sources/TopSwitch/SwitchingChecks.swift)按显示器读取桌面位置、数量和系统左右切换快捷键；点「刷新」只会只读查询，不会发送切换按键或修改系统配置。

[桌面切换器](../Sources/TopSwitchCore/SpaceSwitcher.swift)和[快捷键冲突检测](../Sources/TopSwitchCore/Shortcuts.swift)通过动态加载 SkyLight 私有框架查询系统符号热键与桌面列表。程序尊重你本机的系统设置，绝不会擅自开启已关闭的系统快捷键，也不会在绑定缺失时盲猜默认键；每次实际切换前都会复核目标屏幕、当前桌面和相邻桌面，拿不准时宁可放弃本次请求也不乱切。

---

## 反馈与安全漏洞报告

- **日常提问、建议或普通 Bug**：可以在「设置 → 关于 → 帮助与反馈」或 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 提交。公开提交前请遮盖截图里的账户名、个人路径、文档内容或不愿公开的应用名，不要附原始系统日志或完整偏好文件。
- **怀疑存在安全漏洞**：**请不要把复现细节发到公开 Issue**。请直接通过本仓库的 [GitHub Security 私密漏洞报告入口](https://github.com/Gotit-zhx/top-switch/security/advisories/new) 提交，维护者会私下与你跟进处理。
