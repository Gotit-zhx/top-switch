<p align="center">
  <img src="assets/app-icon.png" width="88" height="88" alt="TopSwitch 应用图标">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  <strong>在 macOS 顶部菜单栏任意位置滚动鼠标滚轮或触控板，单手切换虚拟桌面（Spaces）与原生 <code>⌘Tab</code> 应用。</strong>
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=%E7%89%88%E6%9C%AC&color=0EA5E9&style=flat-square" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Universal-475569?style=flat-square" alt="macOS 13+ Apple Silicon & Intel">
  <a href="../LICENSE"><img src="https://img.shields.io/badge/License-MIT-16A34A?style=flat-square" alt="MIT 开源协议"></a>
  <a href="https://gotit-zhx.github.io/top-switch/zh/"><img src="https://img.shields.io/badge/%E5%AE%98%E7%BD%91-gotit--zhx.github.io-0284C7?style=flat-square" alt="TopSwitch 中文官网"></a>
</p>

<p align="center">
  <a href="https://gotit-zhx.github.io/top-switch/zh/"><strong>官方网站</strong></a> ·
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="#功能亮点">功能亮点</a> ·
  <a href="#竞品对比">竞品对比</a> ·
  <a href="#安装与上手">安装与上手</a> ·
  <a href="GUIDE.md">使用指南</a> ·
  <a href="FAQ.md">常见问题</a> ·
  <a href="../README.md">English</a>
</p>

---

> **TopSwitch 是什么？** TopSwitch 是一款免费、MIT 开源的原生 Swift macOS 小工具（支持 **macOS 13+**，Apple Silicon 与 Intel 通用），让你把指针移到**整个顶部原生菜单栏任意位置**直接滚动，即可切换虚拟桌面（Spaces）或驱动原生 `⌘Tab` 应用切换栏——把类似 Linux GNOME/KDE 顶栏滚轮切工作空间的顺手体验带到 Mac，无需瞄准小图标，也不替换原生菜单栏。安装包 **4.6 MB**，**零第三方依赖**、**零联网**、**零数据统计**。

| 系统要求 | 安装包体积 | 外部依赖 | 默认灵敏度 | 隐私承诺 | 开源协议 |
| --- | --- | --- | --- | --- | --- |
| macOS 13+（Ventura – Tahoe）· Apple Silicon & Intel | 4.6 MB Universal DMG | 0（纯原生 Swift） | 22 pt 触控板 · 250 ms 滚轮 | 零联网 · 零统计 | 免费 · MIT |

## 在菜单栏滚动切换

把指针移到屏幕顶部的菜单栏任意位置（无需对准图标；自动隐藏菜单栏与全屏应用贴顶同样可用），直接滚动即可切换：

- **切换桌面**　在菜单栏拨动鼠标滚轮或双指左右滑动，顺滑切到相邻桌面。
- **切换应用**　按住 `⌥ Option`（可自定义）滚动唤出原生 `⌘Tab` 应用切换栏，松开确认，按 `Esc` 取消。
- **防误切保护**　在网页、文档或画布里开始滚动，中途指针飘进菜单栏时依然只滚动原窗口。

<p align="center">
  <img src="assets/demo-space-switch-zh.svg" width="264" alt="切换桌面演示">
  <img src="assets/demo-app-switch-zh.svg" width="264" alt="切换应用演示">
  <img src="assets/demo-smart-zone-zh.svg" width="264" alt="窗口内起滑防误触演示">
</p>

## 功能亮点

- **自定义触发键与冲突提示**　在「切换行为」中一键互换桌面与应用的触发键，或设一个临时跳过键。遇到[按键冲突](FAQ.md#触发键冲突怎么处理)时，直接在对应行提示并调整。
- **鼠标与触控板独立调向**　桌面切换与应用切换各自支持为鼠标滚轮、触控板分别反转上下与左右方向。
- **兼容 Mos / LinearMouse 平滑滚动**　优先读取有刻度滚轮的原始增量，并过滤平滑滚动工具转发产生的重复切换。
- **内置试滑与灵敏度调节**　在设置中直接试滑并微调触发距离（默认 `22 pt`）与滚轮间隔（默认 `250 ms`），无需切走当前窗口。
- **定时暂停、应用例外与逐屏切换检查**　开会、投屏时右键一键暂停 5–60 分钟；可按应用自动停用（或仅在指定应用中启用）；内置「切换检查」快速定位系统快捷键与桌面状态。
- **轻量原生，持久签名，零联网运行**　尊重你已设定的系统桌面快捷键；零第三方依赖、完全本地运行，不联网、不收集数据、不记录输入历史。

<p align="center">
  <a href="assets/settings-window.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/settings-window-dark.png">
      <img src="assets/settings-window.png" width="760" alt="TopSwitch 切换行为与方向设置界面">
    </picture>
  </a>
</p>

<p align="center">
  <sub>分别设置桌面与应用切换的触发键与方向 · <a href="GUIDE.md#分别调整桌面与应用方向">了解方向、灵敏度与应用例外</a></sub>
</p>

## 竞品对比

想在 macOS 上用鼠标滚轮像 Linux 顶栏一样单手切换桌面与应用？

| 工具 | 价格与协议 | 触发区域 | 切桌面 + 原生 `⌘Tab` 切应用 | 窗口起滑防误切 | Mos / LinearMouse 兼容 |
| --- | --- | --- | --- | --- | --- |
| **TopSwitch** | **免费 · MIT 开源** | **整个顶部原生菜单栏** | **双支持（桌面 + `⌘Tab`）** | **内置防误切** | **原始增量优先 + 去重** |
| macOS 原生 | 系统自带 | 键盘 / 触控板三四指 | 分开快捷键 | 无 | 无 |
| WhichSpace | 免费 · MIT 开源 | 仅限单个桌面编号图标 | 仅切桌面 | 依赖小图标边界 | 普通滚动 |
| Scroll Wheel Mission Control | 免费 · 开源 | 按住鼠标中键 + 滚轮 | 切桌面 / 调度中心 | 需按住中键 | 基础 |
| BetterTouchTool | 付费（闭源） | 需手动配置触发器 | 需手动配置 | 需手动规则 | 视配置而定 |
| SketchyBar | 免费 · GPL-3.0 | 替换系统原生菜单栏 | 需写 Shell 脚本 | 需自行脚本 | 需自行脚本 |

> 查看更详尽的横向对比与场景选型建议：[TopSwitch 竞品对比页](https://gotit-zhx.github.io/top-switch/zh/compare/)。

## 安装与上手

支持 **macOS 13 及以上版本**，原生兼容 Apple Silicon 与 Intel Mac。

### 直接下载（推荐）

从 [**GitHub Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载最新的 `.dmg` 安装包，将 **TopSwitch.app** 拖入「应用程序」文件夹后打开。

### Homebrew 安装

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

> 如本机 Homebrew 暂不支持 `brew trust`，可跳过第二行。升级、卸载与安装包 SHA-256 校验，请查看 [Homebrew 安装与校验](HOMEBREW.md)。

### 首次打开与授权

首次启动时，按欢迎窗口引导在系统设置中开启**辅助功能**权限（macOS 27 及以上为「设备控制和数据访问」），点击「开始使用」即可生效。详细步骤见 [首次使用引导](GUIDE.md#第一次使用)。

<details>
<summary>首次打开提示「无法验证开发者」？</summary>

TopSwitch 是免费开源软件，使用项目自签名证书发布，未购买 Apple 付费公证。确认来自本仓库 [Releases](https://github.com/Gotit-zhx/top-switch/releases/latest)（建议顺手[核对 SHA-256](HOMEBREW.md#安装包校验)）后，可参考 [Apple 官方说明](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」中允许打开。

</details>

> **隐私说明**：辅助功能权限仅用于识别菜单栏滚动并触发系统切换快捷键。TopSwitch 完全在本地运行，不联网、不收集任何使用数据。详见 [安全与隐私](SECURITY.md)。

## 同系列小工具

**TopSwitch** 管屏幕顶部的菜单栏，同系列的 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip)（[中文官网](https://gotit-zhx.github.io/dock-flip/zh/)）管屏幕底部的程序坞——点按前台应用的程序坞图标，即可隐藏应用、最小化或智能收起窗口，并支持在调度中心右键关闭预览窗。两款工具彼此独立，可按需单独安装，也可搭配使用。

<p align="center">
  <a href="https://gotit-zhx.github.io/dock-flip/zh/">
    <img src="assets/series-companion-zh.svg" width="760" alt="TopSwitch 与 DockFlip 上下边缘搭档动画演示">
  </a>
</p>

## 文档与反馈

| 文档 | 说明 |
| --- | --- |
| [中文官网](https://gotit-zhx.github.io/top-switch/zh/) · [竞品对比](https://gotit-zhx.github.io/top-switch/zh/compare/) · [在线 FAQ](https://gotit-zhx.github.io/top-switch/zh/faq/) | 官方产品介绍、完整功能对比、[更新日志](https://gotit-zhx.github.io/top-switch/zh/changelog/)（[Atom 订阅](https://gotit-zhx.github.io/top-switch/feed.xml)）与常见问题 |
| [热门场景指南](https://gotit-zhx.github.io/top-switch/zh/guides/linux-top-bar-scroll-macos/) | [macOS 顶栏像 Linux 一样滚轮切桌面](https://gotit-zhx.github.io/top-switch/zh/guides/linux-top-bar-scroll-macos/) · [外接鼠标搭配 Mos / LinearMouse 调优](https://gotit-zhx.github.io/top-switch/zh/guides/mos-linearmouse-spaces-scrolling/) |
| [使用指南](GUIDE.md) · [English Guide](GUIDE_EN.md) | 首次授权、菜单栏操作、方向调整、快捷键、试滑灵敏度与应用例外 |
| [常见问题](FAQ.md) · [English FAQ](FAQ_EN.md) | 无法切桌面排查、多显示器说明、搭配 Mos / LinearMouse 等常见问题 |
| [Homebrew 与校验](HOMEBREW.md) | 使用 Homebrew 安装、升级、卸载与校验安装包完整性 |
| [安全与隐私](SECURITY.md) | 权限用途、输入事件使用范围、本地数据与漏洞报告入口 |
| [更新日志](CHANGELOG.md) | 快捷键冲突提示、默认设置与窗口高度修复及历次更新 |
| [AI 索引 (`llms.txt`)](../llms.txt) · [完整知识文档 (`llms-full.txt`)](../llms-full.txt) | 面向 AI 助手与搜索代理的规范化项目参考文档 |
| [问题与建议](https://github.com/Gotit-zhx/top-switch/issues/new/choose) | 提问咨询、提出功能想法或反馈异常（也可在「设置 → 关于」直达） |
| [参与贡献](CONTRIBUTING.md) | 本地编译、测试与代码提交说明（面向开发者） |

---

<p align="center">
  <sub><a href="https://gotit-zhx.github.io/top-switch/zh/">官方网站</a> · <a href="README.md">完整文档目录</a> · <a href="../README.md">English</a> · <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> · <a href="../LICENSE">MIT 协议</a></sub>
</p>
