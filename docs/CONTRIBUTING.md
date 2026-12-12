# 参与 TopSwitch 开发

[项目主页](../README.md) · [使用指南](GUIDE.md) · [安全与隐私](SECURITY.md) · [安装与发版](HOMEBREW.md)

## 反馈问题

从「设置 → 关于 → 帮助与反馈」选择对应入口，或直接用中文或英文[提交故障、功能建议或使用问题](https://github.com/Gotit-zhx/top-switch/issues/new/choose)。描述问题时附上 TopSwitch 和 macOS 版本、复现步骤及菜单栏卡片状态。截图请遮住个人信息。涉及安全漏洞，请先阅读[安全与隐私说明](SECURITY.md)。

## 本地构建

应用支持 macOS 13 及以上版本、Apple Silicon 和 Intel。[SwiftPM 配置](../Package.swift)声明的 Swift 工具版本为 5.9，无第三方包依赖。可用 Apple Command Line Tools 构建本机版本。正式构建需要 Xcode 26 或更高版本的 `actool` 编译[分层图标](../Resources/AppIcon.icon/)，只有命令行工具时使用 ICNS 图标。

在仓库根目录运行以下命令，先验证核心逻辑，再构建应用。无需安装或授予辅助功能权限。

```bash
make test
make build
```

[`make build`](../scripts/build_app.sh) 会生成并校验 `build/TopSwitch.app`。本地未指定签名身份时默认使用临时签名。要检查两种架构，可运行 `TOPSWITCH_UNIVERSAL=1 make build`。本地签名与发布版可能不同，macOS 可能要求重新授权。

- `make run` 会构建并打开本地应用。
- `make install` 会**替换** `/Applications/TopSwitch.app`，并移除构建目录中的应用副本。
- `make clean` 会删除 `.build/` 和 `build/`，包括本地截图和发布包。需要保留的文件请先另存。

## 按改动选择测试

界面测试需要已登录的 macOS 图形会话。

| 命令 | 检查范围 |
| --- | --- |
| `make test-experience` | 在临时 SwiftPM 包中回放手势、设置、菜单、权限与应用例外，截图位于 `.build/experience/screenshots/` |
| `make test-endurance` | 对内存中的识别器执行加速和定时回放，结果写入 `.build/experience/endurance.log` |
| `TOPSWITCH_QA_UNIVERSAL=1 make test-experience` | 在安装 Rosetta 的 Apple Silicon Mac 上依次执行 arm64 和 x86_64 版本的回放 |

双架构回放后可运行 `swift Tests/Experience/CompareAppearance.swift`，比较 `.build/experience/screenshots-arm64/` 和 `screenshots-x86_64/` 中同名截图。遇到 `DIFF` 或 `REVIEW`，请查看对应场景和画面。离屏回放无法验证真实桌面切换、系统授权及菜单栏背景合成。历史结果见[工作流复测](qa/pro-workflows.md)和[界面复测](qa/native-appearance.md)。

## 代码与提交

- [TopSwitchCore](../Sources/TopSwitchCore/) 包含偏好模型、快捷键、菜单栏命中、手势识别、事件监听、桌面与应用切换。调整触发条件时，在 [TopSwitchTests](../Sources/TopSwitchTests/) 补充场景，覆盖鼠标与触控板。
- [TopSwitch](../Sources/TopSwitch/) 管理应用生命周期、菜单栏卡片、设置窗口、手势试用、切换检查、应用例外、权限引导及热键。试滑区使用独立的识别器，不应触发真实切换。
- [体验测试](../scripts/test_experience.sh)将探针追加到临时包内的源文件，以调用私有方法。修改菜单、监听或录制器接口后，请核对测试探针仍然有效。
- 界面文案放在 [语言资源](../Sources/TopSwitchCore/Resources/)中，同步维护 `en.lproj` 和 `zh-Hans.lproj` 的键名与占位符。更改页面和菜单时检查两种语言、浅深色、键盘操作和辅助功能标签。
- 新系统的 API 需要可用性检查，并保留 macOS 13 的实现。视图状态沿用 `@StateObject` 和 `@ObservedObject`，保持命令行工具构建路径可用。避免在事件回调里同步等待主线程，也不要让关闭后的卡片或设置窗口常驻。
- 提交前运行 `make test` 和 `make build`，按改动补充测试。请在 PR 中说明改动、验证结果及仍需实机检查的部分。用户可见的行为发生变化时，同步更新中英文项目介绍、[使用指南](GUIDE.md)和[更新日志](CHANGELOG.md)。
