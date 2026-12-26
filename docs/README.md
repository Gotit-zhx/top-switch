# TopSwitch Documentation

[Overview](../README.md) · [简体中文](zh-Hans/README.md) · [Website](https://gotit-zhx.github.io/top-switch/) · [Changelog](CHANGELOG.md)

## User Documentation

For installation, setup, configuration, and troubleshooting:

| Document | Summary |
| --- | --- |
| [User Guide](GUIDE.md) | First-time setup, Accessibility permissions, menu bar controls, Space/app switching, directions, shortcuts, gesture preview, and exclusions |
| [FAQ & Troubleshooting](FAQ.md) | Permissions & privacy, Space switching diagnostics, multi-display, Mos / LinearMouse compatibility, comparisons |
| [Homebrew & SHA-256 Verification](HOMEBREW.md) | Install, upgrade, uninstall via Homebrew Cask, plus manual `.dmg` SHA-256 verification |
| [Security & Privacy](SECURITY.md) | Accessibility event scope, local-only data storage, source audit map, and private vulnerability reporting |
| [Changelog](CHANGELOG.md) | Version history, improvements, and bug fixes (bilingual) |
| [AI / LLM Index](../llms.txt) | Machine-readable [`llms.txt`](../llms.txt) and [`llms-full.txt`](../llms-full.txt) references |

### 中文文档（Simplified Chinese）

- [中文主页](zh-Hans/README.md) · [使用指南](zh-Hans/GUIDE.md) · [常见问题（FAQ）](zh-Hans/FAQ.md) · [Homebrew 与校验](zh-Hans/HOMEBREW.md) · [安全与隐私](zh-Hans/SECURITY.md)

### Animated Previews & Diagrams

- English: [Switch Spaces](assets/demo-space-switch.svg) · [Switch Apps](assets/demo-app-switch.svg) · [Scroll Guard](assets/demo-smart-zone.svg) · [Companion Suite](assets/series-companion.svg) · [Workflow Diagram](assets/workflow-diagram.svg)
- 中文：[切换桌面](assets/demo-space-switch-zh.svg) · [切换应用](assets/demo-app-switch-zh.svg) · [防误触保护](assets/demo-smart-zone-zh.svg) · [上下边缘搭档](assets/series-companion-zh.svg)

## Development & Maintenance

For local builds, contributions, and maintainer workflows:

- [Contributing & Local Build](CONTRIBUTING.md) — build commands, Swift Testing, endurance tests, module layout, and PR workflow
- [Release & Signing Flow](CONTRIBUTING.md#maintainer-release-process) — versioning, GitHub Actions release, `Assets.car` icon build, verification, and post-release cleanup
- [Agent Engineering Guide](../AGENTS.md) — concurrency, lock safety, hot-path boundaries, and sister-repo standards

### Maintainer Notes (Chinese)

Internal QA plans, historical reports, and operational trackers maintained in Chinese:

- [GEO & SEO 现状与维护索引](GEO_SEO.md) — 官网/JSON-LD/`llms.txt` 现状与发版同步清单
- [交互测试方案](qa/plan.md) 与 [体验测试报告](qa/report.md)
- [工作流复测](qa/pro-workflows.md) 与 [原生界面外观复测](qa/native-appearance.md)

> Historical QA reports reflect the version tested at the time; see the [User Guide](GUIDE.md) for current behavior.

## Companion App

[**DockFlip**](https://github.com/Gotit-zhx/dock-flip) turns clicking the active app's Dock icon into a hide, minimize, or window-cycle toggle, and lets you right-click Mission Control previews to close them. Both tools are independent and work great separately or together. [Download DockFlip](https://github.com/Gotit-zhx/dock-flip/releases/latest)

---

[@Gotit-zhx](https://github.com/Gotit-zhx) · [MIT License](../LICENSE)
