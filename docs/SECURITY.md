# TopSwitch 的安全与隐私

[项目主页](../README.md) · [使用指南](GUIDE.md) · [安装与发版](HOMEBREW.md) · [更新日志](CHANGELOG.md)

TopSwitch 在本机处理输入和偏好，不集成联网统计、崩溃上报或自动更新检查。打开[「关于」页面](../Sources/TopSwitch/AboutView.swift)不会发送请求。点按开发者、项目或反馈链接时，默认浏览器会访问 GitHub。TopSwitch 不会自动提交反馈、日志或偏好文件。

## 授权与撤回

TopSwitch 需要辅助功能权限来识别菜单栏滚动，并向 macOS 发送桌面或应用切换按键。未授权时可以先点「无需授权，先试试手势」，也可按 `Esc` 选择「稍后再说」。

[手势试用](../Sources/TopSwitch/GesturePreview.swift)使用独立识别器，只处理试滑区内收到的滚动，计算方向、距离与次数，不发送系统切换请求。

点「打开系统设置」后，由你决定是否授权。[引导窗口](../Sources/TopSwitch/PermissionOnboardingController.swift)会读取系统设置窗口的位置，在空间足够时移到旁边。应用不会重置已有授权。

如要撤回，在「系统设置 → 隐私与安全 → 设备控制和数据访问」中关闭 TopSwitch。旧版系统请前往「隐私与安全性 → 辅助功能」。检测到撤权后，TopSwitch 会停止全局切换监听，并继续检查权限状态。

## 输入事件的使用范围

| 场景 | 程序处理的信息 |
| --- | --- |
| 菜单栏切换已启用 | [全局滚动监听](../Sources/TopSwitchCore/EventTapService.swift)读取滚动位置、位移、阶段、修饰键及来源。为判断手势起点，也会处理菜单栏外的滚动 |
| 使用原生应用切换栏 | 临时监听修饰键变化、按键按下与释放、鼠标左键按下与释放，用于选择、确认和取消。会话结束后关闭该监听 |
| 设置全局快捷键 | [设置热键](../Sources/TopSwitch/GlobalHotKeyMonitor.swift)通过系统注册。[录制器](../Sources/TopSwitch/ShortcutRecorderComponents.swift)使用应用内的按键和鼠标事件，录制期间暂停原设置热键，结束后移除本地监听 |
| 打开菜单栏卡片 | [卡片](../Sources/TopSwitch/AppDelegate.swift)临时接收应用外的左右键按下通知，以便点按外部时关闭。卡片关闭后移除监听 |
| 暂停、当前应用命中例外或两项切换都关闭 | 停用切换事件监听并取消未完成的选择。已启用的设置热键仍可使用。要停止整个程序，请选择「退出 TopSwitch」 |

切换栏打开期间，按 `W`、`S` 等普通键会取消选择，程序不主动给这些键添加 `⌘`。实际按住的修饰键仍会随按键传递。原生切换栏中的 **`Q` 会退出选中的应用，`H` 会隐藏应用**。

## 本地数据

TopSwitch 不保存键入内容、滚动轨迹、屏幕图像或应用使用历史。

- [偏好设置](../Sources/TopSwitchCore/Models.swift)保存方向、阈值、冷却间隔、快捷键、图标及语言等选项。快捷键记录键码和修饰键。[设置窗口](../Sources/TopSwitch/SettingsWindowView.swift)保存上次查看的页签标识 `topswitch.selectedSettingsPane`。手感调整的撤回记录仅在当前设置窗口中保留。
- [应用例外](../Sources/TopSwitch/AppExclusions.swift)通过系统的前台应用通知更新匹配状态。程序在内存中保留最近使用的外部应用名称与标识，以便快速添加例外。只把用户加入例外列表的应用名称和标识写入偏好，不保存应用路径或完整切换记录。
- [临时暂停](../Sources/TopSwitch/SwitchingSession.swift)保存截止时间，用于重启或唤醒后重新判断。到期或提前恢复时会清除记录。
- 「恢复默认设置…」会清空应用例外并结束临时暂停。登录时打开由 [macOS 登录项服务](../Sources/TopSwitch/LaunchAtLoginManager.swift)管理，恢复默认设置不会变更登录项或系统权限。

## 桌面检查与实际切换

[切换检查](../Sources/TopSwitch/SwitchingChecks.swift)按显示器读取桌面位置、数量和左右切换快捷键。点「刷新」不会发送按键或修改系统设置。点「打开键盘设置」或「打开调度中心」后由用户继续操作。

[桌面切换器](../Sources/TopSwitchCore/SpaceSwitcher.swift)和[快捷键冲突检测](../Sources/TopSwitchCore/Shortcuts.swift)通过动态加载 SkyLight 私有框架查询系统符号热键与桌面列表。系统升级或显示器布局变化可能使查询失效。程序不替用户开启已停用的系统桌面快捷键，也不在绑定缺失时猜测默认按键。

实际切换前，程序检查目标屏幕、当前桌面、相邻桌面和按键绑定。无法确认时放弃本次请求。各屏幕使用独立空间时，若发送前指针已经移到另一块屏幕，也会放弃原请求。检查结果只反映读取时的配置，无法保证 macOS 最终完成切换。

## 安全反馈

「设置 → 关于 → 帮助与反馈」提供「使用提问」「功能建议」和「报告问题」三个入口。也可以直接通过 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 提交。公开前请遮住账户、个人路径、文档内容和不希望公开的应用名称。不要上传原始日志、完整偏好文件或签名材料。

如果怀疑存在安全漏洞，请勿把复现细节发到公开 Issue。若仓库的 [Security 页面](https://github.com/Gotit-zhx/top-switch/security)提供私密报告入口，请使用该入口。否则请先向维护者询问私下联系方式。
