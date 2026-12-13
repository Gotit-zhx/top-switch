# TopSwitch 的 macOS 界面与外观复测

2026 年 12 月 12 日 · TopSwitch 1.2.0 · 发行前复测 · macOS 27.2.1 · Apple Silicon

[测试方案](plan.md) · [上轮工作流复测](pro-workflows.md) · [核心测试原始输出](evidence/native/core.txt) · [体验断言原始输出](evidence/native/results.txt) · [使用指南](../GUIDE.md)

## 用户会看到什么

<img src="evidence/native/V11-icons.png" alt="同一套浅色与深色应用图标，右侧依次为运行、暂停、需处理" width="350">

左侧是应用内图标。右侧的菜单栏图标依次表示监听运行、已暂停、需要处理。菜单栏只向系统提供形状，前景由系统决定。当前桌面没有相邻空间时，应用切换仍可以工作，具体原因在卡片里说明。

| 浅色 | 深色 |
|---|---|
| <img src="evidence/native/popover-card.png" alt="正常运行的中文卡片" width="296"> | <img src="evidence/native/V11-menu-dark.png" alt="深色卡片" width="296"> |
| [查看设置窗口](../assets/settings-window.png) | [查看同页深色窗口](evidence/native/V11-settings-dark.png) |
| [查看增强对比度卡片](evidence/native/V11-contrast-light.png) | [查看增强对比度卡片](evidence/native/V11-contrast-dark.png) |
| [查看授权引导](../assets/onboarding-sheet.png) | [查看减少透明度的引导](evidence/native/V11-onboarding-dark.png) |

这些图像由实际视图在离屏窗口绘制。窗口未激活，所以标题栏、关闭按钮、开关和部分按钮呈灰色。卡片以系统窗口底色展示内容，屏幕上的外框、阴影、背景混合和箭头由 NSPopover 绘制。示例里的服务状态由测试控制。

## 原来的问题、预期和处理结果

| 场景 | 改版前 | 合理表现 | 当前处理与是否还需修改 |
|---|---|---|---|
| 进入设置、切换页面 | 自绘侧栏重复展示导航和装饰，重新进入不一定回到原页 | 标题与选中项一致，上次位置可恢复 | **已改**。[原生工具栏](../../Sources/TopSwitch/SettingsToolbar.swift)提供七页。第一次默认打开桌面切换，功能入口直达相关页，完整重置后回到桌面切换 |
| 切换设备方向、编辑快捷键 | 方向反馈和开关分散，页面用了多套徽章与按键样式 | 一行内就能看懂设备、方向、结果和开关 | **已改**。[鼠标和触控板分组](evidence/native/V01-en-appSwitch.png)，[预设键使用分段控件](evidence/native/V01-zh-Hans-shortcuts.png)，[缩小后可以滚到全局热键](evidence/native/V10-small-shortcuts-bottom.png) |
| 点击菜单栏 | 部分异常状态需要用户自己找修改位置 | 从当前状态直接进入能解决问题的页面 | **已改**。[两项全关时直达对应设置](evidence/native/V06-off.png)，[冲突时进入快捷键](evidence/native/V08-legacy-conflict.png)，[长应用名换行](evidence/native/V10-long-en.png) |
| 图标与背景变化 | 包内图标仅含五种普通倍率表示，内部图标单独绘制 | 通用页、卡片和授权拖拽采用同一个标志。菜单栏在不同背景下可辨 | **已改**。三套资源各含 16、32、128、256、512 pt 的 1x 和 2x。菜单栏使用固定 22 × 18 pt 模板，三态靠轮廓区分。Dock 与 Finder 的个性化图标仍需实机验收 |
| 自动外观、强调色及辅助功能 | 装饰和局部自绘样式需要单独适配 | 跟随窗口外观，读得清状态，降低透明度和动画时有对应反馈 | **已改，需系统级复核**。[紫色视图着色](evidence/native/V11-accent.png)覆盖方向箭头。[试用区提高边线对比度](evidence/native/V11-practice.png)。授权完成、切页、试滑和弹出动画读取减少动态效果偏好 |
| 键盘和读屏 | 难以从图标、长名称或重复名称判断操作对象 | 可以用键盘触发主要操作，辅助功能名称包括对应状态或对象 | **已改，仍需完整读屏走查**。卡片的 `⌘ ,`、`⌘ Q` 和引导的回车、Esc 在隔离窗口分别触发一次。检查了[应用例外](evidence/native/V09-exceptions-en.png)、[逐屏诊断](evidence/native/V09-disabled-en.png)及[试滑反馈](evidence/native/V01-zh-Hans-sensitivity-step.png) |

设置采用 Apple 建议的[独立设置窗口](https://developer.apple.com/design/human-interface-guidelines/settings)，配合[系统弹出层](https://developer.apple.com/design/human-interface-guidelines/popovers)、[外观与动态颜色](https://developer.apple.com/design/human-interface-guidelines/dark-mode)以及[标准菜单和工具栏](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)。保留手动改变窗口尺寸的能力。切页默认按内容高度调整，手动改变后保留该尺寸，直至本次关闭。

## 验证方法与结果

- `make test` 通过 **32 / 32**。包括两种语言的键名、占位符和切换逻辑。
- `make test-experience` 通过 **311 / 311**。在 255 项基础上增加 12 项辅助功能检查、22 项外观与操作检查以及 [22 项新装、恢复与升级场景](../../Tests/Experience/LifecycleScenarios.swift)。可查看 [A01–A34](../../Tests/Experience/AccessibilityScenarios.swift) 和 [H01–H22](../../Tests/Experience/AppearanceScenarios.swift)。
- `TOPSWITCH_QA_UNIVERSAL=1 make test-experience` 对 arm64 和 Rosetta 下的 x86_64 各运行一遍 Release。两组均通过 **311 / 311**，断言名称与结果一致。每组 [67 张离屏预览](../../Tests/Experience/InterfaceScenarios.swift)独立计数，不把重复运行累加成新场景。
- [双架构图像比较](../../Tests/Experience/CompareAppearance.swift)将 PNG 解码到相同的 sRGB 空间，比较文件名、尺寸和每通道最大差值。[查看本次结果](evidence/native/comparison.txt)。首次比对发现倒计时跨分钟、手势预览停在动画中间。最终截图使用固定的测试时钟，并在截图容器中关闭过渡。产品保留正常时钟与系统动画设置。
- 同一个窗口由浅转深再回到浅色，验证了实际背景亮度和页面选择。系统将离屏窗口的高对比外观请求归一为普通外观，因此另行在视图环境注入增强对比度和减少透明度偏好，检查文字与背板的实际像素。没有改动全局偏好或当前用户的授权。
- `TOPSWITCH_UNIVERSAL=1 make build` 输出双架构应用。签名、Info.plist、中文与英文词表检查通过。工具链报告部分搜索路径缺失，且忽略了一个不含 x86_64 的 Swift 兼容性静态库。两种架构均完成链接和隔离回放。本机测试使用临时签名和隔离安装目录，正式签名由发布流程完成。

## Liquid Glass 与安装验证

- 修正前两种架构都显示 SDK 13.0。显式传入 SDK 路径后，本机 arm64 和 x86_64 产物均显示 SDK 27.2、最低系统版本 13.0。发布流程在 macOS 26 上再次逐架构读取成品的构建信息，确认系统图标资源存在。
- 新 SDK 的部分辅助功能节点使用富文本。测试读取器支持这类节点，并验证两个滑杆的原生角色、完整名称、数值、单位及实际增减。授权窗口在前台使用玻璃主按钮，失去焦点或启用辅助功能显示偏好时使用标准按钮。
- [安装包验证脚本](../../scripts/test_install.sh)检查 SHA-256、卷完整性、Applications 快捷方式、复制后脱离镜像的签名、最低版本、两个架构、图标与中英文词表。在一次性托管机器上还会[实际启动安装后的程序](../../Tests/Experience/InstalledLaunch.swift)，核对引导窗口、重复启动、原进程的设置窗口与退出重开。用户本机不会同时启动两份产品。
- [耐久测试](evidence/native/endurance.txt)核对模拟连续 8 小时的输入决策与一组按真实时钟投递给内存识别器的输入。实际耗时、调度迟到和识别偏差分别统计。
- 权限与监听结果由生命周期用例注入。测试真实触发了引导、试用、重试、恢复及退出按钮的回调，没有代替用户授予权限。

## 仍需实际桌面验证

1. 在 macOS 13 和较新系统、实体 Intel 与 Apple Silicon 设备上观察真实菜单栏的亮暗壁纸、选中态、弹出层混合、焦点与跨屏变化。分别检查系统的自动切换、石墨色、增强对比度、减少透明度和减少动态效果。
2. 在 Dock 和 Finder 分别查看默认、深色、透明和着色模式。正式版用 Xcode 编译 [AppIcon.icon](../../Resources/AppIcon.icon/icon.json) 中独立的滚轮、箭头和底色，交给[系统图标渲染器](https://developer.apple.com/design/human-interface-guidelines/app-icons/)处理。仅安装命令行工具时保留 ICNS 构建路径。
3. 用 VoiceOver 验证实际朗读顺序与回到菜单栏的焦点，实测拖入系统辅助功能列表及授权后的返回流程。回放仅在自身窗口分派按键和试滑事件，未移动或授权当前使用的应用。
