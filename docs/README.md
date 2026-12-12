# TopSwitch 文档目录

[项目主页](../README.md) · [English Overview](README_EN.md) · [更新日志](CHANGELOG.md)

## 普通用户从这里看

| 你想了解什么 | 去看这篇 |
| --- | --- |
| 怎么调节方向、灵敏度、应用例外，以及切不动时怎么排查 | [使用指南与常见问题](GUIDE.md) |
| 用 Homebrew 安装、升级、卸载，或核对安装包校验值 | [Homebrew 安装与校验](HOMEBREW.md) |
| 辅助功能权限具体用来干什么、本地存了哪些数据 | [安全与隐私](SECURITY.md) |
| 提问、提新想法，或反馈遇到的 Bug | [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) |

也可以直接在软件里打开「设置 → 关于」，点「帮助与反馈」里的对应入口（会在浏览器打开 GitHub 公开表单，提交前记得去掉个人信息）。

[权限引导截图](assets/onboarding-sheet.png) · [菜单栏卡片](assets/popover-card.png) · [设置窗口](assets/settings-window.png) · [关于页面](assets/about.png)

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
