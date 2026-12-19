<p align="center">
  <img src="docs/assets/app-icon.png" width="88" height="88" alt="TopSwitch 应用图标">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  在顶部菜单栏滚动，用鼠标或触控板切换桌面和应用。
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=%E7%89%88%E6%9C%AC&color=0EA5E9&style=flat-square" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Universal-475569?style=flat-square" alt="macOS 13+ Apple Silicon & Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-16A34A?style=flat-square" alt="MIT 开源协议"></a>
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="#功能亮点">功能亮点</a> ·
  <a href="#安装与上手">安装与上手</a> ·
  <a href="docs/GUIDE.md">使用指南</a> ·
  <a href="docs/FAQ.md">常见问题</a> ·
  <a href="docs/README_EN.md">English</a>
</p>

---

## 在菜单栏滚动切换

把指针移到屏幕顶部的菜单栏任意位置（无需对准图标），直接滚动即可切换：

- **切换桌面**　在菜单栏拨动滚轮或双指左右滑动，顺滑切到相邻桌面。
- **切换应用**　按住 `⌥ Option` 滚动唤出原生应用切换栏，松开确认，按 `Esc` 取消。
- **防误切保护**　在网页、文档或画布里开始滚动，中途指针飘进菜单栏时依然只滚动原窗口。

<p align="center">
  <img src="docs/assets/demo-space-switch-zh.svg" width="264" alt="切换桌面">
  <img src="docs/assets/demo-app-switch-zh.svg" width="264" alt="切换应用">
  <img src="docs/assets/demo-smart-zone-zh.svg" width="264" alt="窗口内起滑防误触">
</p>

## 功能亮点

- **自定义触发键**　在「切换行为」中互换桌面与应用的触发键，或设一个临时跳过键。遇到[按键冲突](docs/FAQ.md#触发键冲突怎么处理)时，可直接在对应行调整。
- **鼠标与触控板独立调向**　桌面切换与应用切换各自支持为鼠标滚轮、触控板分别反转上下与左右方向。
- **减少平滑滚动误触**　优先读取滚轮原始增量，过滤同一格滚动产生的重复切换。
- **内置试滑与灵敏度调节**　在设置中直接试滑并微调触发距离与滚轮间隔，无需切走当前窗口。
- **定时暂停与应用例外**　开会、投屏时可一键暂停 5–60 分钟；也可按应用自动停用（或仅在指定应用中启用）。
- **轻量原生，零联网运行**　尊重你已设定的系统桌面快捷键；完全本地运行，不联网、不收集数据、不记录输入历史。

<p align="center">
  <a href="docs/assets/settings-window.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-window-dark.png">
      <img src="docs/assets/settings-window.png" width="760" alt="TopSwitch 切换行为与方向设置界面">
    </picture>
  </a>
</p>

<p align="center">
  <sub>分别设置桌面与应用切换的触发键与方向 · <a href="docs/GUIDE.md#分别调整桌面与应用方向">了解方向、灵敏度与应用例外</a></sub>
</p>

## 安装与上手

支持 **macOS 13 及以上版本**，原生兼容 Apple Silicon 与 Intel Mac。

### 直接下载（推荐）

从 [**GitHub Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载最新的 `.dmg` 安装包，将 **TopSwitch** 拖入「应用程序」文件夹后打开。

### Homebrew 安装

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

> 升级、卸载与安装包 SHA-256 校验，请查看 [Homebrew 安装与校验](docs/HOMEBREW.md)。

### 首次打开与授权

首次启动时，按欢迎窗口引导在系统设置中开启**辅助功能**权限，点击「开始使用」即可生效。详细步骤见 [首次使用引导](docs/GUIDE.md#第一次使用)。

<details>
<summary>首次打开提示「无法验证开发者」？</summary>

TopSwitch 是免费开源软件，使用项目自签名证书发布，未购买 Apple 付费公证。确认来自本仓库 [Releases](https://github.com/Gotit-zhx/top-switch/releases/latest)（建议顺手[核对 SHA-256](docs/HOMEBREW.md#安装包校验)）后，可参考 [Apple 官方说明](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」中允许打开。

</details>

> **隐私说明**：辅助功能权限仅用于识别菜单栏滚动并触发系统切换快捷键。TopSwitch 完全在本地运行，不联网、不收集任何使用数据。详见 [安全与隐私](docs/SECURITY.md)。

## 同系列小工具

**TopSwitch** 管屏幕顶部的菜单栏，同系列的 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) 管屏幕底部的程序坞——点按前台应用的程序坞图标，即可隐藏应用或收放窗口。两款工具彼此独立，可按需单独安装，也可搭配使用。

<p align="center">
  <a href="https://github.com/Gotit-zhx/dock-flip">
    <img src="docs/assets/series-companion-zh.svg" width="760" alt="TopSwitch 与 DockFlip 上下边缘搭档动画演示">
  </a>
</p>

## 文档与反馈

| 文档 | 说明 |
| --- | --- |
| [使用指南](docs/GUIDE.md) | 首次授权、菜单栏操作、方向调整、快捷键、试滑灵敏度与应用例外 |
| [常见问题](docs/FAQ.md) | 无法切桌面排查、多显示器说明、搭配 Mos / LinearMouse 等常见问题 |
| [Homebrew 与校验](docs/HOMEBREW.md) | 使用 Homebrew 安装、升级、卸载与校验安装包完整性 |
| [安全与隐私](docs/SECURITY.md) | 权限用途、输入事件使用范围、本地数据与漏洞报告入口 |
| [更新日志](docs/CHANGELOG.md) | 查看快捷键冲突提示、默认设置与窗口高度修复及历次更新 |
| [问题与建议](https://github.com/Gotit-zhx/top-switch/issues/new/choose) | 提问咨询、提出功能想法或反馈异常（也可在「设置 → 关于」直达） |
| [参与贡献](docs/CONTRIBUTING.md) | 本地编译、测试与代码提交说明（面向开发者） |

---

<p align="center">
  <sub><a href="docs/README.md">完整文档目录</a> · <a href="docs/README_EN.md">English</a> · <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> · <a href="LICENSE">MIT 协议</a></sub>
</p>
