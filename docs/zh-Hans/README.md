<p align="center">
  <img src="../assets/app-icon.png" width="84" height="84" alt="TopSwitch 应用图标">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  在 macOS 顶部菜单栏任意位置滚动鼠标滚轮或触控板，单手切换虚拟桌面（Spaces）与原生 <code>⌘Tab</code> 应用。
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=%E7%89%88%E6%9C%AC&color=0EA5E9&style=flat-square" alt="最新版本"></a>
  <a href="https://github.com/Gotit-zhx/top-switch/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Gotit-zhx/top-switch/ci.yml?branch=main&label=CI&style=flat-square" alt="CI 状态"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Universal-475569?style=flat-square" alt="macOS 13+ Apple Silicon & Intel">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-16A34A?style=flat-square" alt="MIT 开源协议"></a>
</p>

<p align="center">
  <a href="https://gotit-zhx.github.io/top-switch/zh/"><strong>官方网站</strong></a> ·
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="https://gotit-zhx.github.io/top-switch/zh/compare/">竞品对比</a> ·
  <a href="GUIDE.md">使用指南</a> ·
  <a href="FAQ.md">常见问题</a> ·
  <a href="../../README.md">English</a>
</p>

---

TopSwitch（**Gotit-zhx** 出品，`Gotit-zhx/top-switch`）是一款免费、开源的原生 Swift 小工具（支持 **macOS 13+**，Apple Silicon 与 Intel 通用），把整个顶部原生菜单栏变成顺手的外接鼠标滚轮与触控板切换区——直接滚轮切换虚拟桌面（Spaces），按住 `⌥ Option` 滚轮驱动原生 `⌘Tab` 应用切换，无需瞄准小图标，也不替换系统菜单栏。零第三方依赖、完全离线运行。

<p align="center">
  <img src="../assets/demo-space-switch-zh.svg" width="264" alt="切换桌面">
  <img src="../assets/demo-app-switch-zh.svg" width="264" alt="切换应用">
  <img src="../assets/demo-smart-zone-zh.svg" width="264" alt="窗口内起滑防误触">
</p>

## 核心特性

- **全宽菜单栏滚动切换** — 移至顶栏任意位置滚动即可切桌面；按住 `⌥ Option`（可自定义）滚动驱动原生 `⌘Tab` 切换栏，松开确认、`Esc` 取消。
- **窗口起滑防误切** — 在网页、文档或画布内开始滚动，即使指针中途飘进菜单栏，依然只滚动原窗口。
- **兼容 Mos / LinearMouse** — 鼠标滚轮与触控板独立设定方向；优先读取原始滚轮增量并过滤平滑滚动转发产生的重复触发。
- **实时试滑与逐屏检查** — 在设置内直接试滑调节灵敏度（默认 `22 pt` / `250 ms`），支持 5–60 分钟定时暂停、应用例外与逐屏快捷键诊断。
- **轻量、私密、零联网** — 尊重已有系统桌面快捷键；持久签名保留升级后的辅助功能权限，无统计、无联网、不记录输入历史。

<p align="center">
  <a href="../assets/settings-window.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../assets/settings-window-dark.png">
      <img src="../assets/settings-window.png" width="740" alt="TopSwitch 切换行为与方向设置界面">
    </picture>
  </a>
</p>

## 安装

支持 **macOS 13 及以上版本**（Apple Silicon 与 Intel 通用）。

**Homebrew**

```bash
brew install --cask gotit-zhx/tap/topswitch
```

**直接下载** — 从 [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) 获取最新 `.dmg`，将 **TopSwitch.app** 拖入「应用程序」打开，并按引导开启**辅助功能**权限。

<details>
<summary>首次打开提示「无法验证开发者」？</summary>

TopSwitch 是免费开源软件，采用项目自签名证书发布、未购买 Apple 付费公证。确认来自本仓库 [Releases](https://github.com/Gotit-zhx/top-switch/releases/latest)（建议顺手核对 `.sha256`）后，可参考 [Apple 官方说明](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」中允许打开。

</details>

## 同系列搭档

**TopSwitch** 管屏幕顶部的菜单栏，同系列的 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip)（[中文官网](https://gotit-zhx.github.io/dock-flip/zh/)）管屏幕底部的程序坞——点按前台图标收放窗口，在调度中心右键关闭预览。两者独立运行，按需搭配。

<p align="center">
  <a href="https://gotit-zhx.github.io/dock-flip/zh/">
    <img src="../assets/series-companion-zh.svg" width="740" alt="TopSwitch 与 DockFlip 上下边缘搭档">
  </a>
</p>

---

<p align="center">
  <a href="https://gotit-zhx.github.io/top-switch/zh/">官方网站</a> ·
  <a href="https://gotit-zhx.github.io/top-switch/zh/compare/">竞品对比</a> ·
  <a href="GUIDE.md">使用指南</a> ·
  <a href="FAQ.md">常见问题</a> ·
  <a href="HOMEBREW.md">Homebrew 与校验</a> ·
  <a href="SECURITY.md">安全与隐私</a> ·
  <a href="../CHANGELOG.md">更新日志</a> ·
  <a href="https://github.com/Gotit-zhx/top-switch/issues/new/choose">反馈</a>
</p>

<p align="center">
  <sub><a href="../../README.md">English</a> · <a href="../README.md">文档目录</a> · <a href="../CONTRIBUTING.md">参与贡献</a> · <a href="../../llms.txt">llms.txt</a> · <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> · <a href="../../LICENSE">MIT</a></sub>
</p>
