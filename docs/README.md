# TopSwitch 文档目录

[项目主页](../README.md) · [English Overview](README_EN.md) · [更新日志](CHANGELOG.md)

## 普通用户从这里看

| 你想了解什么 | 去看这篇 |
| --- | --- |
| 怎么调节方向、灵敏度、应用例外，以及切不动时怎么排查 | [使用指南与常见问题](GUIDE.md) |
| 用 Homebrew 安装、升级、卸载，或核对安装包校验值 | [Homebrew 安装与校验](HOMEBREW.md) |
| 辅助功能权限具体用来干什么、本地存了哪些数据 | [安全与隐私](SECURITY.md) |
| 提问、提新想法，或反馈遇到的 Bug | [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) |

首次打开请先在[欢迎窗口](assets/onboarding-sheet.png)完成授权。授权后，点按菜单栏图标可暂停或恢复、打开[设置](assets/settings-window.png)或退出。右键点按打开快捷菜单。完整步骤见[第一次使用](GUIDE.md#第一次使用)和[菜单栏与设置](GUIDE.md#菜单栏与设置)。

在[「设置 → 关于」](assets/about.png)中，点「反馈」选择对应的 GitHub 表单。反馈公开可见，提交前请去掉个人信息。

## 开发者与测试记录

- [贡献指南](CONTRIBUTING.md)：本地构建环境、代码结构、测试命令与提 PR 前的检查项。
- [发版与签名说明](HOMEBREW.md#维护者发版)：签名、DMG 校验和 Cask 更新流程。
- [交互测试方案](qa/plan.md) 与 [体验测试报告](qa/report.md)：手势、事件回放、设置与实机补测项目。
- [工作流复测](qa/pro-workflows.md) 与 [原生界面外观复测](qa/native-appearance.md)。

> 历史测试报告中的截图和数据对应当时的版本；当前界面与操作请以本页上方截图和 [使用指南](GUIDE.md) 为准。

## 动效演示素材

- 中文演示：[切换桌面](assets/demo-space-switch-zh.svg) · [切换应用](assets/demo-app-switch-zh.svg) · [防误触保护](assets/demo-smart-zone-zh.svg) · [上下边缘搭档](assets/series-companion-zh.svg) · [交互示意图](assets/workflow-diagram.svg)
- English Demos: [Switch Spaces](assets/demo-space-switch.svg) · [Switch Apps](assets/demo-app-switch.svg) · [Scroll Guard](assets/demo-smart-zone.svg) · [Companion Suite](assets/series-companion.svg)

---

**同系列小工具**：[**DockFlip**](https://github.com/Gotit-zhx/dock-flip) — 再点一下程序坞图标，藏起当前应用或最小化窗口。
