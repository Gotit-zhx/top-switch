<div align="center">

<img src="docs/assets/app-icon.png" alt="TopSwitch Icon" width="112" height="112" />

# TopSwitch

**在 macOS 顶部菜单栏，轻轻一滚，丝滑切换桌面与应用**

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-007AFF?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Arch](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-Universal-111827)](#安装)
[![Homebrew](https://img.shields.io/badge/Homebrew-Cask-FBB040?logo=homebrew&logoColor=white)](docs/HOMEBREW.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-34C759.svg)](LICENSE)

简体中文 | [English](docs/README_EN.md)

[安装下载](#安装) · [界面预览](#界面预览) · [快速上手](#三步快速上手) · [详细指南](docs/GUIDE.md) · [文档中心](docs/README.md)

</div>

---

在多桌面办公时，反复用快捷键或把鼠标移回触控板切屏总是打断心流。**TopSwitch** 把整个 macOS 顶部菜单栏变成你的切屏触控条——**光标移至屏幕最上方，滚动鼠标滚轮或双指轻扫，即可丝滑切换左右桌面；按住 `⌥ Option` 滚动，直接操控系统原生 `⌘ + Tab` 应用切换器**。

纯原生 Swift 打造，零第三方依赖、完全离线无联网、几乎不占内存，贴合 macOS 系统级体验。

<p align="center">
  <img src="docs/assets/workflow-diagram.svg" alt="TopSwitch 顶部菜单栏双模式交互原理图" width="820" />
</p>

---

## 你会喜欢它的理由

- **抬手即切，全屏宽触发**：顶部菜单栏一整条区域都能触发，不用费力瞄准小图标；天然适配多显示器排列、MacBook 刘海屏与全屏应用空间。
- **按住 `⌥ Option` 滚动，直呼原生 `⌘ + Tab`**：不造简陋仿制品，直接驱动 macOS 原生应用切换栏；松开 `⌥` 立即切换，`Esc` 取消，还支持原生 `Q` 退出、`H` 隐藏和点击切换。普通窗口内的 `⌥ + 滚轮` 缩放完全不受影响。
- **鼠标与触控板，各走各的习惯**：自动适配 macOS「自然滚动」，并为**鼠标滚轮**与**触控板手势**分别提供独立反转开关——即使同时用了 **Mos、LinearMouse、Scroll Reverser** 等第三方滚轮增强工具，也能完美顺手。
- **稳准防误触，绝不乱跳**：
  - 切到最左或最右桌面自动止步，不再多滚一下误回跳；
  - 自动过滤触控板惯性余波与滚轮回弹，单次轻扫稳切一屏；
  - 网页滚动时不慎划到顶部菜单栏也不会误切桌面。
- **原生美学，可隐身运行**：遵循 Apple macOS 设计语言，支持隐藏顶部状态栏图标，随时按 **`⌃⌥⌘ ,`** 呼出设置。
- **100% 离线隐私安全**：无联网请求、无统计埋点、绝不记录任何键盘输入，代码完全开源透明（详见 [安全与隐私说明](docs/SECURITY.md)）。

---

## 界面预览

<table>
  <tr>
    <td align="center" width="56%" rowspan="2">
      <img src="docs/assets/settings-window.png" alt="TopSwitch 独立设置窗口" width="420" />
      <br />
      <sub><strong>「TopSwitch 设置」独立窗口</strong><br />macOS 系统设置风格分组表单，方向映射实时可见，滚轮与触控板独立反转</sub>
    </td>
    <td align="center" width="44%">
      <img src="docs/assets/popover-card.png" alt="TopSwitch 菜单栏控制中心卡片" width="248" />
      <br />
      <sub><strong>极简菜单栏控制卡片</strong><br />一键启停、状态一目了然，拒绝信息噪音</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="44%">
      <img src="docs/assets/onboarding-sheet.png" alt="TopSwitch 原生辅助功能授权窗口" width="300" />
      <br />
      <sub><strong>一步拖拽式权限引导</strong><br />自动清理旧签名残留，图标拖入列表即刻生效</sub>
    </td>
  </tr>
</table>

---

## 安装

### 方式一：使用 Homebrew 安装（推荐）

支持 Apple Silicon 与 Intel，升级自动保留辅助功能权限：

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust gotit-zhx/top-switch
brew install --cask topswitch
```

> 提示：Homebrew 7+ 默认要求对第三方 Tap 执行一次 `brew trust` 才允许加载安装（旧版本如无 `brew trust` 子命令可跳过该行）。升级使用 `brew upgrade --cask topswitch`，彻底卸载使用 `brew uninstall --cask --zap topswitch`。更多说明见 [Homebrew 指南](docs/HOMEBREW.md)。

### 方式二：下载 DMG 安装包（GitHub Releases）

1. 前往 [Releases 页面](https://github.com/Gotit-zhx/top-switch/releases) 下载最新的 `TopSwitch-x.y.z.dmg`。
2. 双击打开 DMG 镜像，将 `TopSwitch.app` 直接拖入右侧 **Applications（应用程序）** 文件夹。
3. 由于项目采用开源持久化证书签名（未接入付费 Apple Developer ID 公证），若首次双击提示「已损坏或无法验证开发者」，在终端执行一次 `xattr -cr /Applications/TopSwitch.app` 即可正常打开。

<details>
<summary><strong>方式三：从源码本地编译（仅需系统 Command Line Tools，无需完整 Xcode）</strong></summary>

```bash
git clone https://github.com/Gotit-zhx/top-switch.git
cd top-switch

# 编译并直接安装到 /Applications/TopSwitch.app
make install
```

</details>

---

## 三步快速上手

1. **启动应用**：在「应用程序」或聚焦搜索中打开 **TopSwitch**。
2. **授予辅助功能权限**：首次打开会自动弹出简洁引导窗，点击 **「打开系统设置」**，在「辅助功能」列表中开启 **TopSwitch** 开关，或直接按住引导窗左侧的 TopSwitch 图标拖入列表，**无需重启立即生效**。
3. **开始体验**：把光标移到屏幕顶部菜单栏，滚一下滚轮试试！

### 常用操作速查

| 你想做什么 | 操作方式 |
| --- | --- |
| 切换左侧 / 右侧桌面 | 光标移至顶部菜单栏 + 滚动滚轮 / 双指左右滑动 |
| 切换正在运行的应用 | 光标移至顶部菜单栏 + 按住 **`⌥ Option`** 滚动，松开 `⌥` 确认 |
| 取消切换 / 退出或隐藏选中应用 | 呼出原生 `⌘ + Tab` 期间按 **`Esc`** / **`Q`** / **`H`** |
| 随时打开设置（隐藏图标后也适用） | 全局快捷键 **`⌃⌥⌘ ,`** 或重新打开 `TopSwitch` |

---

## 文档导航

所有进阶指南、更新日志与开发者文档均统一整理在 [`docs/`](docs/) 目录中：

- [详细使用指南与常见问题（含 Mos / LinearMouse 搭配技巧）](docs/GUIDE.md)
- [Homebrew 安装、更新与发版指南](docs/HOMEBREW.md)
- [更新日志 (CHANGELOG)](docs/CHANGELOG.md)
- [安全与隐私说明 (SECURITY)](docs/SECURITY.md)
- [贡献指南与项目架构 (CONTRIBUTING)](docs/CONTRIBUTING.md)
- [文档中心总目录](docs/README.md)

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源，欢迎 Star、反馈建议或提交 Pull Request。
